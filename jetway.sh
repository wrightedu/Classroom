#!/bin/bash

jw() (
    local SCRIPT_DIR
    local COMMAND

    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    source "${SCRIPT_DIR}/jetwayFunctions.sh" || return 1

    COMMAND="$1"

    if [[ $# -eq 0 ]]; then
        echo "Usage: jw <command>"
    return 1
    fi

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
