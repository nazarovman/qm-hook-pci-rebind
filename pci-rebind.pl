#!/usr/bin/perl -w
use strict;
use warnings;
use POSIX qw(strftime);
use File::Basename;

my $VMID = shift;
my $PHASE = shift;

my $SCRIPT_DIR = dirname(__FILE__);
my $FILENAME = "${SCRIPT_DIR}/pci-rebind-${VMID}.list";
my @DEVICES;

open(my $fh, '<', $FILENAME) or die "Can't open file $FILENAME: $!";
while (my $line = <$fh>) {
    chomp $line;
    $line =~ s/^\s+|\s+$//g;
    push @DEVICES, $line if $line;
}
close($fh);

if ($PHASE eq 'post-stop') {
    print "VM $VMID is fully stopped. Executing host script...\n";

    # Required root
    if ($< != 0) {
        print STDERR "Error: Required root (sudo).\n";
        exit 1;
    }

    print "=== Returning PCI-devices to host ===\n";

    foreach my $DEV (@DEVICES) {
        print "----------------------------------------\n";
        print "Process: $DEV\n";

        # Check. Does device exists?
        if (! -d "/sys/bus/pci/devices/$DEV") {
            print "Warning: Device $DEV does not exist. Skip.\n";
            next;
        }

        # Check. Does any driver attached?
        if (-l "/sys/bus/pci/devices/$DEV/driver") {
            my $CURRENT_DRIVER = basename(readlink("/sys/bus/pci/devices/$DEV/driver"));
            print "Current driver: $CURRENT_DRIVER\n";

            # Detach current driver
            if (open(my $fh, '>', "/sys/bus/pci/drivers/$CURRENT_DRIVER/unbind")) {
                print $fh "$DEV";
                close($fh);
                print "Success detached $CURRENT_DRIVER\n";
            } else {
                print "Fail. Can not be detached $CURRENT_DRIVER\n";
            }
        } else {
            print "Device driver already detached\n";
        }

        # Init native driver search
        if (open(my $fh, '>', "/sys/bus/pci/drivers_probe")) {
            print $fh "$DEV";
            close($fh);
            print "drivers_probe request posted\n";

            sleep 1;

            # Check. Which driver was attached?
            if (-l "/sys/bus/pci/devices/$DEV/driver") {
                my $NEW_DRIVER = basename(readlink("/sys/bus/pci/devices/$DEV/driver"));
                print "New driver: $NEW_DRIVER\n";
            } else {
                print "Warning: Native driver did not attached\n";
            }
        } else {
            print "drivers_probe request error\n";
        }
    }

    print "----------------------------------------\n";
    print "=== All devices processed ===\n";
}

sub basename {
    my $path = shift;
    $path =~ s|/+$||;
    my @parts = split('/', $path);
    return $parts[-1] || '/';
}

exit 0;
