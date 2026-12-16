#!/bin/bash

# Initializes or checks an existing Jetway workspace
# Inputs:
#       $1 - Configuration file path
# Outputs:
#       0 - Workspace successfully initialized or verified
#       1 - Workspace initialization or verification failed
# State Changes:
#       Creates the .jetway directory if needed
#       Creates the JSON configuration file if needed
#       Configures the GitHub organization if needed
#       Configures the class roster if needed
jetwayInit() {

    # Declare local variables
    local CONFIG_DIR=".jetway"
    local CONFIG_FILE="$CONFIG_DIR/config.json"

    # Check if jq is installed
    if ! command -v jq >/dev/null 2>&1; then
        echo "Error: Jetway requires jq."
        return 1
    fi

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

        if ! jq -n '{
            general: {},
            assignments: {}
        }' > "$CONFIG_FILE"; then
            echo "Failed to create configuration file: $CONFIG_FILE"
            return 1
        fi

        echo "Created configuration file: $CONFIG_FILE"

    else
        echo "Configuration file already exists."
    fi

    # if the configuration file is invalid, exit with an error
    if ! configValidate "$CONFIG_FILE"; then
        return 1
    fi

    echo "Configuration is valid."

    # if GitHub authentication is not valid, exit with an error
    if ! isGitAuth; then
        return 1
    fi

    # if the organization is not configured, prompt the user to configure it
    if ! configPromptOrganization "$CONFIG_FILE"; then
        return 1
    fi

    # if the roster is not configured, prompt the user to configure it
    if ! configPromptRoster "$CONFIG_FILE"; then
        return 1
    fi

    echo
    echo "Jetway workspace initialized successfully."
    return 0
}

# Retrieves a value from the JSON configuration file
# Inputs:
#       $1 - Configuration file path
#       $@ - Configuration keys representing the JSON path
# Outputs:
#       Value associated with the specified path
#       Nonzero - Configuration is invalid or value does not exist
# State Changes:
#       None
configGetValue() {

    local CONFIG_FILE="$1"
    shift

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Check if a configuration path was provided
    if [[ $# -eq 0 ]]; then
        echo "No configuration path provided." >&2
        return 1
    fi

    # Retrieve the configuration value
    jq -r --args '
        getpath($ARGS.positional) |
        if . == null then
            error("Configuration value does not exist.")
        else
            .
        end
    ' "$@" < "$CONFIG_FILE"
}

# Validates the JSON configuration file
# Inputs:
#       CONFIG_FILE - Path to the JSON configuration file
# Outputs:
#       0 - Configuration is valid
#       1 - Configuration is invalid
# State Changes:
#       None
configValidate() {

    local CONFIG_FILE="$1"

    # Check if the configuration file exists
    if [[ ! -f "$CONFIG_FILE" ]]; then
        echo "Configuration file does not exist."
        return 1
    fi

    # Validate JSON syntax and required structure
    if ! jq -e -s '
        length == 1 and
        (.[0] |
            type == "object" and
            (.general | type == "object") and
            (.assignments | type == "object")
        )
    ' "$CONFIG_FILE" >/dev/null 2>&1; then

        echo "Invalid Jetway configuration file."
        return 1
    fi

    return 0
}

# Sets a value within the JSON configuration file
# Inputs:
#       $1 - Configuration file path
#       $2 - Value to store
#       Remaining arguments - JSON configuration path
# Outputs:
#       0 - Configuration value successfully updated
#       1 - Configuration update failed
# State Changes:
#       Updates the JSON configuration file
configSetValue() {

    # Check if required arguments were provided
    if [[ $# -lt 3 ]]; then
        echo "Insufficient configuration arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"
    local VALUE="$2"
    local TEMP_FILE

    shift 2

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Create a temporary configuration file
    if ! TEMP_FILE=$(mktemp "${CONFIG_FILE}.XXXXXX"); then
        echo "Failed to create temporary configuration file." >&2
        return 1
    fi

    # Update the configuration value
    if ! jq --arg VALUE "$VALUE" --args '
        setpath($ARGS.positional; $VALUE)
    ' "$@" < "$CONFIG_FILE" > "$TEMP_FILE"; then

        rm -f "$TEMP_FILE"
        echo "Failed to update configuration value." >&2
        return 1
    fi

    # Validate the updated configuration
    if ! configValidate "$TEMP_FILE" >&2; then
        rm -f "$TEMP_FILE"
        return 1
    fi

    # Replace the original configuration file
    if ! mv "$TEMP_FILE" "$CONFIG_FILE"; then
        rm -f "$TEMP_FILE"
        echo "Failed to save configuration file." >&2
        return 1
    fi

    return 0
}

# Adds a new assignment to the JSON configuration file
# Inputs:
#       $1 - Configuration file path
#       $2 - Assignment name
# Outputs:
#       0 - Assignment successfully added
#       1 - Assignment creation failed
# State Changes:
#       Adds a new assignment object to the configuration file
configAddAssignment() {

    if [[ $# -ne 2 ]]; then
        echo "Invalid assignment arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"
    local ASSIGNMENT="$2"
    local TEMP_FILE

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Validate the assignment name
    if [[ ! "$ASSIGNMENT" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        echo "Invalid assignment name: $ASSIGNMENT" >&2
        return 1
    fi

    # Check if the assignment already exists
    if jq -e --arg ASSIGNMENT "$ASSIGNMENT" '
        .assignments | has($ASSIGNMENT)
    ' "$CONFIG_FILE" >/dev/null; then

        echo "Assignment already exists: $ASSIGNMENT" >&2
        return 1
    fi

    # Create a temporary configuration file
    if ! TEMP_FILE=$(mktemp "${CONFIG_FILE}.XXXXXX"); then
        echo "Failed to create temporary configuration file." >&2
        return 1
    fi

    # Add the new assignment
    if ! jq --arg ASSIGNMENT "$ASSIGNMENT" '
        .assignments[$ASSIGNMENT] = {}
    ' "$CONFIG_FILE" > "$TEMP_FILE"; then

        rm -f "$TEMP_FILE"
        echo "Failed to add assignment: $ASSIGNMENT" >&2
        return 1
    fi

    # Validate the updated configuration
    if ! configValidate "$TEMP_FILE" >&2; then
        rm -f "$TEMP_FILE"
        return 1
    fi

    # Replace the original configuration file
    if ! mv "$TEMP_FILE" "$CONFIG_FILE"; then
        rm -f "$TEMP_FILE"
        echo "Failed to save configuration file." >&2
        return 1
    fi

    echo "Created assignment: $ASSIGNMENT"
    return 0
}

# Lists all assignments in the JSON configuration file
# Inputs:
#       $1 - Configuration file path
# Outputs:
#       Names of all configured assignments
#       0 - Assignments successfully retrieved
#       1 - Failed to retrieve assignments
# State Changes:
#       None
configListAssignments() {

    if [[ $# -ne 1 ]]; then
        echo "Invalid configuration arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Retrieve all assignment names
    if ! jq -r '.assignments | keys[]' "$CONFIG_FILE"; then
        echo "Failed to retrieve assignments." >&2
        return 1
    fi

    return 0
}

# Removes an assignment from the JSON configuration file
# Inputs:
#       $1 - Configuration file path
#       $2 - Assignment name
# Outputs:
#       0 - Assignment successfully removed
#       1 - Assignment removal failed
# State Changes:
#       Removes an assignment object from the configuration file
configRemoveAssignment() {

    if [[ $# -ne 2 ]]; then
        echo "Invalid assignment arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"
    local ASSIGNMENT="$2"
    local TEMP_FILE

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Check if the assignment exists
    if ! jq -e --arg ASSIGNMENT "$ASSIGNMENT" '
        .assignments | has($ASSIGNMENT)
    ' "$CONFIG_FILE" >/dev/null; then

        echo "Assignment does not exist: $ASSIGNMENT" >&2
        return 1
    fi

    # Create a temporary configuration file
    if ! TEMP_FILE=$(mktemp "${CONFIG_FILE}.XXXXXX"); then
        echo "Failed to create temporary configuration file." >&2
        return 1
    fi

    # Remove the assignment
    if ! jq --arg ASSIGNMENT "$ASSIGNMENT" '
        del(.assignments[$ASSIGNMENT])
    ' "$CONFIG_FILE" > "$TEMP_FILE"; then

        rm -f "$TEMP_FILE"
        echo "Failed to remove assignment: $ASSIGNMENT" >&2
        return 1
    fi

    # Validate the updated configuration
    if ! configValidate "$TEMP_FILE" >&2; then
        rm -f "$TEMP_FILE"
        return 1
    fi

    # Replace the original configuration file
    if ! mv "$TEMP_FILE" "$CONFIG_FILE"; then
        rm -f "$TEMP_FILE"
        echo "Failed to save configuration file." >&2
        return 1
    fi

    echo "Removed assignment: $ASSIGNMENT"
    return 0
}

# Prompts the user for a GitHub organization if not configured
# Inputs:
#       $1 - Configuration file path
# Outputs:
#       0 - Organization successfully configured and verified
#       1 - Organization configuration failed
# State Changes:
#       Saves the organization to the configuration file if needed
configPromptOrganization() {

    if [[ $# -ne 1 ]]; then
        echo "Invalid configuration arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"
    local ORGANIZATION

    if ! configValidate "$CONFIG_FILE" >&2; then
        return 1
    fi

    # Check if an organization is already configured
    if ORGANIZATION=$(configGetValue "$CONFIG_FILE" general organization 2>/dev/null); then
        if [[ -n "$ORGANIZATION" ]]; then

            echo "Organization already configured: $ORGANIZATION"

            if ! checkOrganizationOwnership "$ORGANIZATION"; then
                return 1
            fi

            return 0
        fi
    fi

    # Prompt for a GitHub organization
    while true; do

        if ! read -r -p "Enter GitHub organization: " ORGANIZATION; then
            echo "Organization configuration cancelled." >&2
            return 1
        fi

        if [[ -n "$ORGANIZATION" ]]; then
            break
        fi

        echo "Organization cannot be empty."

    done

    # Verify organization ownership
    if ! checkOrganizationOwnership "$ORGANIZATION"; then
        return 1
    fi

    # Save the verified organization
    if ! configSetValue "$CONFIG_FILE" "$ORGANIZATION" general organization; then
        return 1
    fi

    echo "Organization configured: $ORGANIZATION"

    return 0
}

# Prompts the user to select a class roster if not configured
# Inputs:
#       $1 - Configuration file path
# Outputs:
#       0 - Roster successfully configured and validated
#       1 - Roster configuration failed
# State Changes:
#       Saves the roster path to the configuration file if needed
configPromptRoster() {
    if [[ $# -ne 1 ]]; then
        echo "Invalid configuration arguments." >&2
        return 1
    fi

    local CONFIG_FILE="$1"
    local ROSTER
    local FILE
    local CSV_FILES=()
    local VALID_ROSTERS=()

    # Validate the configuration file
    if ! configValidate "$CONFIG_FILE"; then
        return 1
    fi

    # Check if a roster is already configured
    if ROSTER=$(configGetValue "$CONFIG_FILE" general roster 2>/dev/null); then
        if [[ -n "$ROSTER" ]]; then
            echo "Roster already configured: $ROSTER"

            if validateRosterCSV "$ROSTER"; then
                return 0
            fi

            echo "Configured roster is no longer valid."
        fi
    fi

    # Discover CSV files in the current directory
    for FILE in ./*.csv
    do
        [[ -f "$FILE" ]] && CSV_FILES+=("$FILE")
    done

    # Check if any CSV files exist
    if [[ ${#CSV_FILES[@]} -eq 0 ]]; then
        echo "--------------------------------------------------------------------"
        echo "Error: No CSV files found in $(pwd)." >&2
        echo "Please create a class roster CSV file." >&2
        echo "For roster creation instructions, see:" >&2
        echo "https://github.com/wrightedu/Classroom#class-roster-format" >&2
        echo "--------------------------------------------------------------------"

        return 1
    fi

    # Identify valid roster CSV files
    for FILE in "${CSV_FILES[@]}"
    do
        if validateRosterCSV "$FILE" >/dev/null 2>&1; then
            VALID_ROSTERS+=("$FILE")
        fi
    done

    # Check if any valid roster files exist
    if [[ ${#VALID_ROSTERS[@]} -eq 0 ]]; then
        echo "--------------------------------------------------------------------"
        echo "Error: No valid roster CSV files found." >&2
        echo "Expected format: Name,Email,Role,Username" >&2
        echo "For roster formatting requirements, see:" >&2
        echo "https://github.com/wrightedu/Classroom#class-roster-format" >&2
        echo "--------------------------------------------------------------------"
        return 1
    fi

    # Prompt the user to select a valid roster
    if ! ROSTER=$(selectCSVFile "${VALID_ROSTERS[@]}"); then
        return 1
    fi

    # Remove the leading ./ from the roster path
    ROSTER="${ROSTER#./}"

    # Save the selected roster to the configuration file
    if ! configSetValue "$CONFIG_FILE" "$ROSTER" general roster; then
        return 1
    fi

    echo "Roster configured: $ROSTER"
    return 0
}
