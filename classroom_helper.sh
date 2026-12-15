# Displays the usage information for the WSU Classroom tools
# Inputs:
#       None
# Outputs:
#       Prints usage information for WSU_classroom, cloneRepositories,
#       checkDueDate, and checkInvites commands
# State Changes:
#       None
usage() {
    echo
    echo "                                  WSU Classroom"
    echo "=========================================================================================="
    echo "Usage:"
    echo "  WSU_classroom -O <organization> -A <assignment> -T <template> -C <csv_file>"
    echo "  WSU_classroom -h"
    echo
    echo "Required Options:"
    echo "  -O organization   GitHub organization where repositories will be created"
    echo "  -A assignment     Assignment name used when generating repository names"
    echo "  -T template       GitHub template repository in owner/repository format"
    echo "  -C csv_file       Class roster CSV containing Name, Email, Role, and Username"
    echo
    echo "=========================================================================================="
    echo
    echo "Other Options:"
    echo "  -h                Show this help message and exit"
    echo
    echo "=========================================================================================="
    echo
    echo "Additional Commands:"
    echo
    echo "  cloneRepositories"
    echo "      Clone repositories listed in a generated repository-links CSV file."
    echo "      The command prompts for the CSV file and destination directory."
    echo
    echo "  checkDueDate -D \"MM/DD/YYYY [HH:MM AM/PM]\" <repository-directory>"
    echo "      Check cloned student repositories for an eligible push on or before"
    echo "      the assignment deadline."
    echo
    echo "      -D due_date      Assignment deadline."
    echo "                       If no time is provided, defaults to 11:59 PM."
    echo
    echo "  checkInvites -O <organization> -A <assignment> -C <csv_file>"
    echo "      Check student repository invitation statuses and optionally resend"
    echo "      missing or pending invitations."
    echo
    echo "      -O organization   GitHub organization containing the repositories."
    echo "      -A assignment     Assignment name used in repository names."
    echo "      -C csv_file       Class roster CSV containing Name, Email, Role, and Username."
    echo
    echo "=========================================================================================="
    return 0
}

# Displays the usage information for the repository generation command
# Inputs:
#       None
# Outputs:
#       Prints usage information for the repository generation command
# State Changes:
#       None
repoGenerationUsage() {
    echo
    echo "Usage: WSU_classroom -O <organization> -A <assignment> -T <template> -C <csv_file>"
    echo
    echo "Required Options:"
    echo "  -O organization   GitHub organization where repositories will be created"
    echo "  -A assignment     Assignment name used when generating repository names"
    echo "  -T template       GitHub template repository in owner/repository format"
    echo "  -C csv_file       Class roster CSV containing Name, Email, Role, and Username"
    echo
    echo "Run 'WSU_classroom -h' for more information."
    return 0
}

# Grants a TA read access to a student's repository
# Inputs:
#       TA - GitHub username of the TA
#       STUDENT_EMAIL - Email address of the student
#       ORGANIZATION - GitHub organization
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
# Outputs:
#       Grants the TA read access to the student's repository
# State Changes:
#       The TA is granted read access to the student's repository
grantTAAccess() {

    # Declare local variables
    local TA="$1"
    local STUDENT_EMAIL="$2"
    local ORGANIZATION="$3"
    local ASSIGNMENT="$4"
    local CURRENT_TERM="$5"

    local EMAIL_ID
    local REPO_NAME

    EMAIL_ID=$(generateEmailIdentifier "$STUDENT_EMAIL")
    REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

    echo "Giving $TA read access to $REPO_NAME"

    gh api \
        -X PUT \
        "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$TA" \
        -f permission="pull" >/dev/null </dev/null
}

# Creates a private repository for a student and grants the student write access
# Inputs:
#       NAME - Name of the student
#       EMAIL - Email address of the student
#       USERNAME - GitHub username of the student
#       ORGANIZATION - GitHub organization
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
#       TEMPLATE - Template repository to use for creating the new repository
# Outputs:
#       Creates a private repository for the student and grants the student write access
# State Changes:
#       A private repository is created for the student, and the student is granted write access
createStudentRepo() {

    # Declare local variables
    local NAME="$1"
    local EMAIL="$2"
    local USERNAME="$3"
    local ORGANIZATION="$4"
    local ASSIGNMENT="$5"
    local CURRENT_TERM="$6"
    local TEMPLATE="$7"

    local EMAIL_ID
    local REPO_NAME

    # Verify that all required fields are present
    if [[ -z "$NAME" || -z "$EMAIL" || -z "$ROLE" || -z "$USERNAME" ]]; then
        echo "Error: Missing required roster field." >&2
        return 1
    fi

    # Verify that the role is supported
    case "$ROLE" in
        Student | TA | Teacher | Instructor)
            ;;
    *)
            echo "Error: Invalid roster role '$ROLE'." >&2
            return 1
            ;;
    esac

    EMAIL_ID=$(generateEmailIdentifier "$EMAIL")
    REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

    echo "Creating student repository $REPO_NAME"

    # Create the repository using the specified template and grant the student write access
    if gh repo create "$ORGANIZATION/$REPO_NAME" \
        --template "$TEMPLATE" \
        --private >/dev/null </dev/null
    then
        gh api \
            -X PUT \
            "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$USERNAME" \
            -f permission="push" >/dev/null </dev/null
        return 0
    else
        echo "Error: Failed to create repository $REPO_NAME" >&2
        return 1
    fi
}

# Exports the generated repository links to a CSV file
# Inputs:
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
#       GENERATED_REPO_LINKS - Array of generated repository links
# Outputs:
#       Creates a CSV file containing the repository links
# State Changes:
#       A CSV file is created containing the repository links
exportRepoLinks() {

    # Declare local variables
    local ASSIGNMENT="$1"
    local CURRENT_TERM="$2"
    
    shift 2

    local GENERATED_REPO_LINKS=("$@")
    local OUTPUT_FILE="${ASSIGNMENT}-${CURRENT_TERM}-repo-links.csv"

    # Check if there are any generated repository links to export
    if [[ ${#GENERATED_REPO_LINKS[@]} -eq 0 ]]; then
        echo "No repositories were created. No links to export."
        return 1
    fi

    # Only write the header when csv file does not exist
    if [[ ! -f "$OUTPUT_FILE" ]]; then
        echo "Name,Repository Link" > "$OUTPUT_FILE"
    fi

    # Sort the generated repository links by name and export them to the CSV file
    printf "%s\n" "${GENERATED_REPO_LINKS[@]}" \
    | awk -F',' '{
        split($1, name, " ")
        print name[length(name)] "," $0
    }' \
    | sort -t',' -k1,1 \
    | cut -d',' -f2- \
    >> "$OUTPUT_FILE"

    echo "Exported repo links to $(pwd)/$OUTPUT_FILE"
}

# Generates a unique identifier from an email address by removing the domain and any periods
# Inputs:
#       EMAIL - Email address to generate the identifier from
# Outputs:
#       Returns the unique identifier derived from the email address
# State Changes:
#       None
generateEmailIdentifier() {

    # Declare local variables
    local EMAIL="$1"
    local IDENTIFIER="${EMAIL%@*}"
    
    IDENTIFIER="${IDENTIFIER//./}"

    echo "$IDENTIFIER"
}

# Creates a private repository for a TA and grants the TA write access
# Inputs:
#       EMAIL - Email address of the TA
#       USERNAME - GitHub username of the TA
#       ORGANIZATION - GitHub organization
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
# Outputs:
#       Creates a private repository for the TA and grants the TA write access
# State Changes:
#       A private repository is created for the TA, and the TA is granted write access
createTARepo() {

    # Declare local variables
    local EMAIL="$1"
    local USERNAME="$2"
    local ORGANIZATION="$3"
    local ASSIGNMENT="$4"
    local CURRENT_TERM="$5"
    local TEMPLATE="$6"

    local EMAIL_ID
    local REPO_NAME

    EMAIL_ID=$(generateEmailIdentifier "$EMAIL")
    REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

    echo "Creating TA repository $REPO_NAME"

    if gh repo create "$ORGANIZATION/$REPO_NAME" \
        --template "$TEMPLATE" \
        --private >/dev/null </dev/null
    then
        gh api \
            -X PUT \
            "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$USERNAME" \
            -f permission="push" >/dev/null </dev/null

        return 0
    else
        echo "Error: Failed to create TA repository $REPO_NAME" >&2
        return 1
    fi
}

# Checks if the CSV file contains any TAs
# Inputs:
#       CSV_FILE - CSV file containing names, GitHub usernames, and roles
# Outputs:
#       Returns 0 (true) if the CSV file contains any TAs, otherwise returns 1 (false)
# State Changes:
#       None
hasTAs() {

    # Declare local variables
    local CSV_FILE="$1"
    local NAME
    local EMAIL
    local ROLE
    local USERNAME

    while IFS=',' read -r NAME EMAIL ROLE USERNAME || [[ -n "$NAME" ]]
    do
        ROLE=${ROLE//$'\r'/}

        if [[ "$ROLE" == "TA" ]]; then
            return 0
        fi

    done < "$CSV_FILE"

    return 1
}

# Displays a summary of the configuration and actions taken
# Inputs:
#       ORGANIZATION - GitHub organization
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
#       TEMPLATE - Template repository to use for creating new repositories
#       CSV_FILE - CSV file containing names, GitHub usernames, and roles
#       CREATE_TA_REPOS - Flag indicating whether to create TA repositories
#       GRANT_TA_ACCESS - Flag indicating whether to grant TAs access to student repositories
# Outputs:
#       Prints a summary of the configuration and actions taken to the console
# State Changes:
#       None
configurationSummary() {

    # Declare local variables
    local ORGANIZATION="$1"
    local ASSIGNMENT="$2"
    local CURRENT_TERM="$3"
    local TEMPLATE="$4"
    local CSV_FILE="$5"
    local CREATE_TA_REPOS="$6"
    local GRANT_TA_ACCESS="$7"
    local STUDENT_COUNT=0
    local TA_COUNT=0
    local INSTRUCTOR_COUNT=0
    local INVALID_USERS=()
    local NAME
    local EMAIL
    local ROLE
    local USERNAME
    local INVALID_USER
    local INVALID_NAME
    local INVALID_EMAIL
    local INVALID_ROLE
    local INVALID_USERNAME
    local REPO_LINKS_FILE="$(pwd)/${ASSIGNMENT}-${CURRENT_TERM}-repo-links.csv"

    while IFS=',' read -r NAME EMAIL ROLE USERNAME || [[ -n "$NAME" ]]
    do
        # Skip header
        [[ "$NAME" == "Name" ]] && continue

        # Remove carriage returns
        NAME=${NAME//$'\r'/}
        EMAIL=${EMAIL//$'\r'/}
        ROLE=${ROLE//$'\r'/}
        USERNAME=${USERNAME//$'\r'/}

        # Skip empty lines
        if [[ -z "$NAME" && -z "$EMAIL" && -z "$ROLE" && -z "$USERNAME" ]]; then
            continue
        fi

        # Count roles
        case "$ROLE" in
            Student)
                ((STUDENT_COUNT++))
                ;;
            TA)
                ((TA_COUNT++))
                ;;
            Teacher | Instructor)
                ((INSTRUCTOR_COUNT++))
                ;;
        esac

        # Store information for invalid GitHub users
        if ! isGitHubUserValid "$USERNAME"; then
            INVALID_USERS+=("$NAME|$EMAIL|$ROLE|$USERNAME")
        fi

    done < "$CSV_FILE"

    echo
    echo "================================================"
    echo "              CONFIGURATION SUMMARY"
    echo "================================================"    
    echo
    echo "Organization:             $ORGANIZATION"
    echo "Assignment:               $ASSIGNMENT"
    echo "Term:                     $CURRENT_TERM"
    echo "Template:                 $TEMPLATE"
    echo "Roster:                   $CSV_FILE"
    echo "Repository Exported to:   $REPO_LINKS_FILE"
    echo
    echo "Students:                 $STUDENT_COUNT"
    echo "TAs:                      $TA_COUNT"
    echo "Instructors:              $INSTRUCTOR_COUNT"
    echo "Invalid usernames:        ${#INVALID_USERS[@]}"
    echo
    echo "Create TA repos:          $CREATE_TA_REPOS"
    echo "Grant TA access:          $GRANT_TA_ACCESS"

    if [[ ${#INVALID_USERS[@]} -gt 0 ]]; then
        echo
        echo "Invalid GitHub users:"

        for INVALID_USER in "${INVALID_USERS[@]}"
        do
            IFS='|' read -r \
                INVALID_NAME \
                INVALID_EMAIL \
                INVALID_ROLE \
                INVALID_USERNAME <<< "$INVALID_USER"

            echo
            echo "  $INVALID_NAME ($INVALID_ROLE)"
            echo "    Email:     $INVALID_EMAIL"
            echo "    Username:  $INVALID_USERNAME"
        done
    fi

    echo
    echo "================================================"  
}

# Formats a due date string into UTC format
# Inputs:
#       DUE_DATE - Due date string in the format "MM/DD/YYYY [HH:MM AM/PM]"
# Outputs:
#       Returns the due date in UTC format "YYYY-MM-DDTHH:MM:SSZ"
# State Changes:
#       None
formatDueDate() {
    local DUE_DATE="$1"
    local DATE_FORMAT
    local LOCAL_TIMESTAMP

    # did the user provide a time? If not, default to 11:59 PM
    case "$DUE_DATE" in
        *[AaPp][Mm])
            # add seconds to the time if not provided
            DUE_DATE="${DUE_DATE% *}:00 ${DUE_DATE##* }"
            ;;
        *)
            # no time provided, default to 11:59 PM
            DUE_DATE="$DUE_DATE 11:59:00 PM"
            ;;
    esac

    DATE_FORMAT="%m/%d/%Y %I:%M:%S %p"

    # if the user is on macOS, we need to parse differently
    if [[ "$(uname)" == "Darwin" ]]; then
        # convert the due date to a local timestamp
        LOCAL_TIMESTAMP=$(date -j -f "$DATE_FORMAT" "$DUE_DATE" "+%s") || return 1

        # convert the timestamp to UTC
        date -u -r "$LOCAL_TIMESTAMP" "+%Y-%m-%dT%H:%M:%SZ"
    else
        # linux / WSL
        date -u -d "$DUE_DATE" "+%Y-%m-%dT%H:%M:%SZ"
    fi
}

# Formats a UTC timestamp into the local timezone
# Inputs:
#       UTC_TIME - UTC timestamp in the format "YYYY-MM-DDTHH:MM:SSZ"
# Outputs:
#       Returns the timestamp in the local timezone in the format "MM/DD/YYYY HH:MM:SS AM/PM"
# State Changes:
#       None
formatLocalTime() {
    local UTC_TIME="$1"
    local TIMESTAMP

    if [[ "$(uname)" == "Darwin" ]]; then
        # Parse the GitHub timestamp as UTC
        TIMESTAMP=$(TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%SZ" \
            "$UTC_TIME" "+%s") || return 1

        # Display the timestamp using the computer's local timezone
        TZ="$(readlink /etc/localtime | sed 's|.*/zoneinfo/||')" \
            date -r "$TIMESTAMP" "+%m/%d/%Y %I:%M:%S %p"
    else
        # Linux / WSL
        date -d "$UTC_TIME" "+%m/%d/%Y %I:%M:%S %p"
    fi
}

# Prompts the user to select a CSV file
# Inputs:
#       $@ - Optional list of CSV file paths
# Outputs:
#       Selected CSV file path
#       0 - CSV file successfully selected
#       1 - No CSV files found or invalid selection
#       2 - CSV selection cancelled
# State Changes:
#       None
selectCSVFile() {
    local CSV_FILES=()
    local CSV_COUNT
    local SELECTION
    local CONFIRM
    local FILE
    local i

    # Use supplied CSV files if provided
    if [[ $# -gt 0 ]]; then
        for FILE in "$@"
        do
            [[ -f "$FILE" ]] && CSV_FILES+=("$FILE")
        done
    else
        # Discover CSV files in the current directory
        for FILE in ./*.csv
        do
            [[ -f "$FILE" ]] && CSV_FILES+=("$FILE")
        done
    fi

    CSV_COUNT=${#CSV_FILES[@]}

    # Check if any CSV files were found
    if [[ "$CSV_COUNT" -eq 0 ]]; then
        echo "Error: No CSV files found in $(pwd)." >&2
        return 1
    fi

    # Confirm selection if only one CSV file exists
    if [[ "$CSV_COUNT" -eq 1 ]]; then
        echo "Found CSV file:" >&2
        echo "  ${CSV_FILES[0]}" >&2
        echo >&2

        if ! read -r -p "Would you like to use this file? (Y/N) [Y]: " CONFIRM; then
            return 2
        fi

        CONFIRM="${CONFIRM:-Y}"

        if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
            echo "CSV selection cancelled." >&2
            return 2
        fi

        echo "${CSV_FILES[0]}"
        return 0
    fi

    # Display available CSV files
    echo "CSV files found:" >&2
    echo >&2

    for ((i=0; i<CSV_COUNT; i++))
    do
        echo "$((i + 1)). ${CSV_FILES[$i]}" >&2
    done

    echo >&2

    # Prompt the user to select a CSV file
    if ! read -r -p "Select a CSV file (1-$CSV_COUNT): " SELECTION; then
        return 2
    fi

    # Validate the selection
    if [[ ! "$SELECTION" =~ ^[1-9][0-9]*$ ]] || (( SELECTION < 1 || SELECTION > CSV_COUNT )); then
        echo "Error: Invalid selection." >&2
        return 1
    fi

    # Return the selected CSV file
    echo "${CSV_FILES[$((SELECTION - 1))]}"
    return 0
}

# Validates the format and contents of a class roster CSV file
# Inputs:
#       CSV_FILE - Path to the class roster CSV file
# Outputs:
#       0 - Roster CSV is valid
#       1 - Roster CSV is invalid
# State Changes:
#       None
validateRosterCSV() {
    local CSV_FILE="$1"
    local HEADER
    local EXPECTED_HEADER="Name,Email,Role,Username"
    local NAME
    local EMAIL
    local ROLE
    local USERNAME
    local EMAIL_ID
    local USED
    local USED_EMAIL_IDS=()

    # Check if the CSV file exists
    if [[ ! -f "$CSV_FILE" ]]; then
        echo "Error: CSV file '$CSV_FILE' not found." >&2
        return 1
    fi

    # Check if the CSV file is readable
    if [[ ! -r "$CSV_FILE" ]]; then
        echo "Error: CSV file '$CSV_FILE' is not readable." >&2
        return 1
    fi

    # Check if the CSV file is empty
    if [[ ! -s "$CSV_FILE" ]]; then
        echo "Error: CSV file '$CSV_FILE' is empty." >&2
        return 1
    fi

    # Read and validate the CSV header
    IFS= read -r HEADER < "$CSV_FILE"
    HEADER=${HEADER//$'\r'/}

    if [[ "$HEADER" != "$EXPECTED_HEADER" ]]; then
        echo "Error: Invalid roster CSV format." >&2
        echo "Expected: $EXPECTED_HEADER" >&2
        echo "Found: $HEADER" >&2
        return 1
    fi

    # Validate each entry in the roster
    while IFS=',' read -r NAME EMAIL ROLE USERNAME || [[ -n "$NAME" ]]
    do
        # Skip the header
        [[ "$NAME" == "Name" ]] && continue

        # Remove carriage returns
        NAME=${NAME//$'\r'/}
        EMAIL=${EMAIL//$'\r'/}
        ROLE=${ROLE//$'\r'/}
        USERNAME=${USERNAME//$'\r'/}

        # Skip empty lines
        if [[ -z "$NAME" && -z "$EMAIL" && -z "$ROLE" && -z "$USERNAME" ]]; then
            continue
        fi

        # Verify that all required fields are present
        if [[ -z "$NAME" || -z "$EMAIL" || -z "$ROLE" || -z "$USERNAME" ]]; then
            echo "Error: Missing required roster field." >&2
            return 1
        fi

        # Verify that the role is supported
        case "$ROLE" in
            Student | TA | Teacher | Instructor)
                ;;
            *)
                echo "Error: Invalid roster role '$ROLE'." >&2
                return 1
                ;;
        esac

        # Generate the email identifier
        EMAIL_ID=$(generateEmailIdentifier "$EMAIL")

        # Check for duplicate repository identifiers
        for USED in "${USED_EMAIL_IDS[@]}"
        do
            if [[ "$USED" == "$EMAIL_ID" ]]; then
                echo "Error: Duplicate repository identifier '$EMAIL_ID'." >&2
                return 1
            fi
        done

        # Store the email identifier
        USED_EMAIL_IDS+=("$EMAIL_ID")

    done < "$CSV_FILE"

    echo "Roster CSV validation successful."
    return 0
}
