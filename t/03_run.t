use v5.14;
use warnings;
use utf8;
use open IO => ':utf8', ':std';

use Test::More;
use lib '.';
use t::Util;

test option => q(-e 's/foo/X/'),       stdin => "\e[31mfoo\e[m bar\n", expect => "\e[31mX\e[m bar\n";
test option => q('s/o/0/g'),           stdin => "foo\nboo\n",          expect => "f00\nb00\n";
test option => q(-e s/a/b/ -e s/b/c/), stdin => "a\n",                 expect => "c\n";
test option => q(-n -e 's/a/A/p'),     stdin => "a\nb\n",              expect => "A\n";
test option => q(-e 's/a/A/p'),        stdin => "a\n",                 expect => "A\nA\n";
test option => q(-e 's/$/!/'),         stdin => "a\nb",                expect => "a!\nb!";
test option => q(-e 's/日本語/X/'),    stdin => "\e[31m日本\e[m語\n",  expect => "\e[31mX\e[m\n";
test option => q(-e 's/a/日本/'),       stdin => "a\n",                 expect => "日本\n";

is ansised('-e', 's/a/b', '/dev/null')->run->status, 2, "bad script";
is ansised('--undefined', '/dev/null')->run->status, 2, "undefined option";
is ansised()->run->status, 2, "no script";
is ansised('-e', 's/a/b/', '/nonexistent/file')->run->status, 2, "missing file";

# file argument and invalid UTF-8, read as raw bytes
{
    use File::Temp qw(tempfile);
    my($fh, $file) = tempfile(UNLINK => 1);
    binmode $fh;
    print $fh "a\xffb\nb\n";
    close $fh;
    my $err = File::Temp->new;
    open my $out, '-|:raw', "$^X -Ilib script/ansised -e s/b/B/ $file 2>" . $err->filename
	or die;
    my $got = do { local $/; <$out> };
    close $out;
    is $got, "a\xffb\nB\n", 'invalid UTF-8 line passed through';
    my $msg = do { local $/; open my $e, '<', $err->filename; <$e> };
    like $msg, qr/^ansised: /, 'warning for invalid UTF-8';
}

done_testing;
