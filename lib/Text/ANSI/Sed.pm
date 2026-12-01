package Text::ANSI::Sed;
our $VERSION = "0.01";

use v5.14;
use warnings;

use Exporter 'import';
our @EXPORT_OK = qw(ansi_replace);

use Text::ANSI::Fold 2.40 qw(:regex);

my $seq_re = qr/${csi_re}|${ctrl_string_re}/;

sub ansi_replace {
    my($text, $re, $replacement, %opt) = @_;

    # $pre[$p]: sequences just before character $p of $plain
    # ($pre[length $plain] holds the trailing ones)
    my @pre = ('');
    my $plain = '';
    my @part = split /(${seq_re})/, $text;
    while (@part) {
	my $str = shift @part;
	for my $c (split //, $str) {
	    $plain .= $c;
	    push @pre, '';
	}
	$pre[-1] .= shift @part if @part;
    }

    my @match;
    my $code = ref $replacement eq 'CODE';
    if ($opt{global}) {
	while ($plain =~ /$re/g) {
	    push @match, [ $-[0], $+[0], $code ? $replacement->() : $replacement ];
	}
    } elsif ($plain =~ /$re/) {
	push @match, [ $-[0], $+[0], $code ? $replacement->() : $replacement ];
    }
    ${$opt{count}} = @match if $opt{count};
    return $text unless @match;

    my $len = length $plain;
    my $out = '';
    my $p = 0;
    for my $m (@match) {
	my($s, $e, $r) = @$m;
	$out .= $pre[$_] . substr($plain, $_, 1) for $p .. $s - 1;
	if ($s == $e) {
	    # insertion: before the sequences at $s, except at the end
	    $out .= $s < $len ? $r . $pre[$s] : $pre[$s] . $r;
	    $pre[$s] = '';
	    $p = $s;
	} else {
	    $out .= join '', $pre[$s], $r, @pre[$s + 1 .. $e - 1];
	    $p = $e;
	}
    }
    $out .= $pre[$_] . substr($plain, $_, 1) for $p .. $len - 1;
    $out . $pre[$len];
}

1;
