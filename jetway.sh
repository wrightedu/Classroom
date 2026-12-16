#!/bin/bash

JETWAY_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Main function for the Jetway side of the script
# Inputs:
#       COMMAND - The command to execute
# Outputs:
#       Executes the requested Jetway command
# State Changes:
#       Creates a subshell to execute the command
jw() (
    local COMMAND

    source "$JETWAY_SCRIPT_DIR/jetwayFunctions.sh" || return 1
    source "$JETWAY_SCRIPT_DIR/wsu_classroom.sh" || return 1
    source "$JETWAY_SCRIPT_DIR/classroom_git_checks.sh" || return 1
    source "$JETWAY_SCRIPT_DIR/classroom_helper.sh" || return 1

    # if no command is provided, print usage and exit with an error
    if [[ $# -eq 0 ]]; then
        echo "Usage: jw <command>"
        return 1
    fi

    COMMAND="$1"
    shift

    case "${COMMAND}" in
        init)
            jetwayInit "$@"
            ;;

        *)
            echo "Unknown command: ${COMMAND}"
            return 1
            ;;
    esac
)
