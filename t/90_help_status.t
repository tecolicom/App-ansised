use strict;
use warnings;
use Test::More;

for my $opt ('-h', '--help') {
    my $out = qx{"$^X" -Ilib script/ansised $opt};
    is $? >> 8, 0, "status 0: ansised $opt";
}

done_testing;
