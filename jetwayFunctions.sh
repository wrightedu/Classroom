#!/bin/bash

# Initializes or checks an existing Jetway workspace
# Inputs:
#       None
# Outputs:
#       Prints the configuration status
# State Changes:
#       Creates the .jetway directory if needed
#       Creates the configuration file if needed
jetwayInit() {

    # Declare local variables
    local CONFIG_DIR=".jetway"
    local CONFIG_FILE="$CONFIG_DIR/config"

    # Check if the configuration directory exists
    if [[ ! -d "$CONFIG_DIR" ]]; then

        if ! mkdir "$CONFIG_DIR"; then
            echo "Failed to create configuration directory: $CONFIG_DIR"
            return 1
        fi

        echo "Created configuration directory: $CONFIG_DIR"

    else
        echo "Configuration directory already exists."
    fi

    # Check if the configuration file exists
    if [[ ! -f "$CONFIG_FILE" ]]; then

        if ! touch "$CONFIG_FILE"; then
            echo "Failed to create configuration file: $CONFIG_FILE"
            return 1
        fi

        echo "Created configuration file: $CONFIG_FILE"

    else
        echo "Configuration file already exists."
    fi

    # TODO: Prompt user for needed configuration information

    # TODO: Check if roster exists

    # TODO: Validate roster format

    # TODO: Call helper function if roster is missing
}

configSectionExists() {

    local CONFIG_FILE="$1"
    local SECTION="$2"

    [[ -r "$CONFIG_FILE" ]] || return 1

    grep -Fxq "[$SECTION]" "$CONFIG_FILE"

}

# Retrieves the value of a key in a specific section of the configuration file
# Inputs:
#       CONFIG_FILE - The path to the configuration file
#       SECTION - The section in the configuration file
#       KEY - The key whose value is to be retrieved
# Outputs:
#       Prints the value of the key if found, otherwise returns 1
# State Changes:
#       None
configGetValue() {

    local CONFIG_FILE="$1"
    local SECTION="$2"
    local KEY="$3"

    [[ -r "$CONFIG_FILE" ]] || return 1

    awk -v SECTION="$SECTION" -v KEY="$KEY" '
        /^\[.*\]$/ {
            IN_SECTION = ($0 == "[" SECTION "]")
            next
        }

        IN_SECTION && index($0, KEY "=") == 1 {
            print substr($0, length(KEY) + 2)
            FOUND = 1
            exit
        }

        END {
            if (!FOUND)
                exit 1
        }
    ' "$CONFIG_FILE"
}
