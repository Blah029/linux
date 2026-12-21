#!/usr/bin/env bash


usage() {
    cat << EOF
Disconnect and reconnect PCIE WiFi card.
Usage: sudo $(basename "${BASH_SOURCE[0]}") [options]

Options:
    -h, --help                      Print help and exit
    -b, --bus <bus address>         PCIE bus address of the device to reset. Default 0000:02:00.0
EOF
    exit
}


die() {
    echo >&2 -e "${1-}\n"
    usage
    exit
}


parse_arguments() {
    # Defaults
    bus="0000:83:00.0"

    # Parse flags and named parameters
    while :; do
        case "${1-}" in
            -h | --help) usage;;
            -b | --bus)
                bus="${2-}"
                shift
                ;;
            # Exit if an unexpected option is passed
            -?*) die "Unexpected option: $1";;
            # If no matches, break while loop to parse positional parameters
            *) break;;
        esac
        shift
    done

    # Parse positional parameters
    args=("$@")

    # Check for required named parameters
    [[ -z "${bus-}" ]] && die "Missing required parameter: --bus"
}


main() {
    logger "Resetting PCIE device ${bus-} (WiFi)"
    #echo 1 > /sys/bus/pci/devices/"${bus}"/remove
    #echo 1 > /sys/bus/pci/rescan
    echo 1 | sudo tee /sys/bus/pci/devices/"${bus}"/remove > /dev/null
    echo 1 | sudo tee /sys/bus/pci/rescan > /dev/null
}


parse_arguments "$@"
main

