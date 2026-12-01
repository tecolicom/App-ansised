package App::ansised;
our $VERSION = "0.01";

use v5.14;
use warnings;

sub parse_script {
    my $script = shift;
    my $fail = sub { die "ansised: $_[0]: $script\n" };

    $script =~ /\As(?<d>[^\w\s\\])/ or $fail->("unsupported command");
    my $d = quotemeta $+{d};
    $script =~ m{
	\A s $d
	(?<pat>  (?: \\. | [^\\$d] )* ) $d
	(?<repl> (?: \\. | [^\\$d] )* ) $d
	(?<flag> .* ) \z
    }xs or $fail->("unterminated s command");
    my($pat, $repl, $flag) = @+{qw(pat repl flag)};

    $flag =~ /\A[gimsxep]*\z/ or $fail->("unknown flag");
    my %f = map { $_ => 1 } split //, $flag;
    my $mod = join '', grep { $f{$_} } qw(i m s x);

    my $re = eval { length $mod ? qr/(?$mod)$pat/ : qr/$pat/ }
	// $fail->(_first_line($@));

    my $replacement = do {
	no strict;
	no warnings;
	if ($f{e}) {
	    $repl =~ s/\\($d)/$1/g;
	    eval "sub { $repl }";
	} else {
	    $repl =~ /\0/ and $fail->("NUL in replacement");
	    eval "sub { qq\0$repl\0 }";
	}
    } // $fail->(_first_line($@));

    return {
	re          => $re,
	replacement => $replacement,
	global      => !!$f{g},
	print       => !!$f{p},
    };
}

sub _first_line {
    my $msg = shift;
    $msg =~ s/\n.*//s;
    $msg =~ s/ at \(eval \d+\) line \d+.*//;
    $msg;
}

1;
