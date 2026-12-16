# Checks if the user is authenticated with GitHub using the GitHub CLI (gh)
# If not authenticated, prompts the user to log in
# Inputs:
#		None
# Outputs:
#		Prints message whether the user is authenticated or not
# State Changes:
#		May change the authentication state of the GitHub CLI (gh) if the user chooses to log in
isGitAuth() {

    local CHOICE

    if gh auth status >/dev/null 2>&1; then
        echo "GH is authenticated with GitHub."
        return 0
    fi

    echo "GH is not authenticated with GitHub."

    read -r -p "Would you like to log in now? (Y/N): " CHOICE

    if [[ "$CHOICE" =~ ^[Yy]$ ]]; then
        if gh auth login; then
            return 0
        fi

        echo "GitHub authentication failed."
        return 1
    fi

    echo "GitHub authentication is required."
    return 1
}

# Checks if the user is an owner of the specified GitHub organization
# Inputs:
#		ORGANIZATION - the name of the GitHub organization
# Outputs:
#		Prints message whether the user is an owner of the organization or not
# State Changes:
#		None
checkOrganizationOwnership() {

    # Declare local variables
    local ORGANIZATION="$1"
    local USERNAME
    local ROLE

    USERNAME=$(gh api user --jq '.login')
    ROLE=$(gh api "/orgs/$ORGANIZATION/memberships/$USERNAME" --jq '.role' 2>/dev/null)

    if [ $? -ne 0 ]; then
        echo "$USERNAME is not a part of the $ORGANIZATION organization."
        return 1
    fi

    if [ "$ROLE" != "admin" ]; then
        echo "$USERNAME is not an owner of $ORGANIZATION"
        return 1
    fi

    echo "$USERNAME is an owner of the $ORGANIZATION"
}

# Checks if the specified GitHub username is valid
# Inputs:
#		USERNAME - the GitHub username to check
# Outputs:
#		Returns 0 if the username is valid, 1 if not
# State Changes:
#		None
isGitHubUserValid() {
	local USERNAME="$1"

    if gh api "users/$USERNAME" >/dev/null 2>&1; then
        return 0
    else
        return 1
    fi
}

# Determines the current academic term based on the current date of local system
# Inputs:
#		None
# Outputs:
#		Prints the current academic term in the format of fYY, sYY, or suYY
# State Changes:
#		None
getCurrentTerm() {

    # Declare local variables
    local CURRENT_TERM=0
    local MONTH=$((10#$(date +%m)))
    local YEAR=$((10#$(date +%y)))

    # if the current month is between July and November, it's Fall term (fYY)
    if (( MONTH >= 7 && MONTH <= 11 )); then
        CURRENT_TERM="f${YEAR}"
    # if the current month is December, it's Spring term of the next year (sYY)
    elif (( MONTH == 12 )); then
        CURRENT_TERM="s$(printf "%02d" $((YEAR + 1)))"
    # if the current month is between January and March, it's Spring term (sYY)
    elif (( MONTH <= 3 )); then
        CURRENT_TERM="s${YEAR}"
    else
        CURRENT_TERM="su${YEAR}"
    fi
    echo "$CURRENT_TERM"
}

# Generates a repository name based on the assignment name, email identifier, and current term
# Inputs:
#		ASSIGNMENT - the assignment name
#		USERNAME - the email identifier (derived from the student's email)
#		TERM - the current academic term
# Outputs:
#		Prints the generated repository name in the format of assignment-emailidentifier-term
# State Changes:
#		None
generateRepoName() {
    
    # Declare local variables
    local ASSIGNMENT="$1"
    local USERNAME="$2"
    local TERM="$3"
    local REPO_NAME

    REPO_NAME="${ASSIGNMENT}-${USERNAME}-${TERM}"
    echo "$REPO_NAME"
}

# Allows the user to edit the assignment name and/or term for repository naming
# Inputs:
#		ASSIGNMENT - the assignment name
#		CURRENT_TERM - the current academic term
# Outputs:
#		Prints the final assignment name and term after user edits
# State Changes:
#		None
editRepoName() {

    # Declare local variables
    local ASSIGNMENT="$1"
    local CURRENT_TERM="$2"

    local REPO_NAME
    local choice

    REPO_NAME="${ASSIGNMENT}-email-${CURRENT_TERM}"

    # Allow the user to edit the assignment name and/or term for repository naming
    while true
    do
        echo
        echo "Based on your input, repository names will be in the following format:"
        echo "$REPO_NAME"
        echo
        echo "1. Use default format"
        echo "2. Edit assignment name (currently \`$ASSIGNMENT\`)"
        echo "3. Edit term (currently \`$CURRENT_TERM\`)"
        echo "4. Cancel and exit"
        echo

        read -p "Enter your choice (1-4) [1]:" choice

        choice="${choice:-1}"

        case $choice in
            1)
                break
                ;;
            2)
                read -p "Enter new assignment name [$ASSIGNMENT]: " NEW_ASSIGNMENT
                ASSIGNMENT="${NEW_ASSIGNMENT:-$ASSIGNMENT}"
                REPO_NAME="${ASSIGNMENT}-email-${CURRENT_TERM}"
                ;;

            3)
                read -p "Enter new term [$CURRENT_TERM]: " NEW_TERM
                CURRENT_TERM="${NEW_TERM:-$CURRENT_TERM}"
                REPO_NAME="${ASSIGNMENT}-email-${CURRENT_TERM}"
                ;;
            4)
                echo "Exiting..."
                exit 1
                ;;
            *)
                echo "Invalid choice. Please enter a number between 1 and 4."
                ;;
        esac
    done

    echo "$ASSIGNMENT,$CURRENT_TERM"
}

# Checks if the specified template repository exists and is a template repository
# Inputs:
#		TEMPLATE - the name of the template repository (in the format owner/repo)
# Outputs:
#		Prints message whether the template repository exists and is a template repository or not
# State Changes:
#		None
checkTemplateRepo() {
    local TEMPLATE="$1"
    if ! gh repo view "$TEMPLATE" >/dev/null 2>&1; then
        echo "Error: Template repository '$TEMPLATE' does not exist."
        return 1
    fi

    if [[ "$(gh api "repos/$TEMPLATE" --jq '.is_template')" != "true" ]]; then
        echo "Error: '$TEMPLATE' is not a template repository."
        return 1
    fi

    echo "Using template repository: $TEMPLATE"
}

# Checks if a repository already exists in the specified GitHub organization
# Inputs:
#       OUTPUT_FILE - CSV file containing previously created repository links
#       REPO_NAME - the repository name to check
# Outputs:
#       Returns 0 if the repository exists, 1 if it does not
repoExists() {

    # Local variables
    local OUTPUT_FILE="$1"
    local REPO_NAME="$2"

    # Check if the output file exists
    if [[ ! -f "$OUTPUT_FILE" ]]; then
        echo "No output file found. Assuming no repositories have been created yet."
        return 1
    fi

    # Check if repo is in the output file
    if awk -F, -v repo="$REPO_NAME" '
        NR > 1 {
            link = $2
            sub(/\r$/, "", link)
            sub(/\/$/, "", link)
            n = split(link, parts, "/")

            if (parts[n] == repo) {
                found = 1
                exit
            }
        }
        END {
            exit !found
        }
    ' "$OUTPUT_FILE"; then
        echo "Repository '$REPO_NAME' already exists."
        return 0
    else
        echo "Repository '$REPO_NAME' does not exist."
        return 1
    fi
}

# Processes the CSV file containing names, GitHub usernames, and roles, and creates repositories accordingly
# Inputs:
#       CSV_FILE - CSV file containing names, GitHub usernames, and roles
#       ORGANIZATION - GitHub organization
#       ASSIGNMENT - Assignment name
#       CURRENT_TERM - Current academic term
#       TEMPLATE - Template repository to use for creating new repositories
#       CREATE_TA_REPOS - Flag indicating whether to create TA repositories (Y/N)
#       GRANT_TA_ACCESS - Flag indicating whether to grant TAs access to student repositories (Y/N)
# Outputs:
#       Creates repositories for students and TAs, and grants access to TAs if specified
# State Changes:
#       Repositories are created for students and TAs, and TAs are granted access to student repositories if specified
processRoster() {

    # Declare local variables
    local CSV_FILE="$1"
    local ORGANIZATION="$2"
    local ASSIGNMENT="$3"
    local CURRENT_TERM="$4"
    local TEMPLATE="$5"
    local CREATE_TA_REPOS="$6"
    local GRANT_TA_ACCESS="$7"

    local TAS=()
    local STUDENTS=()

    local NAME
    local EMAIL
    local ROLE
    local USERNAME
    local EMAIL_ID
    local TA
    local TA_USERNAME
    local STUDENT
    local STUDENT_EMAIL
    local GENERATED_REPO_LINKS=()
    local REPO_NAME
    local OUTPUT_FILE="${ASSIGNMENT}-${CURRENT_TERM}-repo-links.csv"
    local FAILED_REPOS=0

    # Validate the class roster before creating repositories
    if ! validateRosterCSV "$CSV_FILE"; then
        return 1
    fi

    # Making the output user friendly
    echo
    echo "========================================"
    echo "        PROCESSING REPOSITORIES         "
    echo "========================================"
    echo

    # Read the CSV file line by line, skipping the header, and process each entry
    while IFS=',' read -r NAME EMAIL ROLE USERNAME || [[ -n "$NAME" ]]
    do
        [[ "$NAME" == "Name" ]] && continue

        NAME=${NAME//$'\r'/}
        EMAIL=${EMAIL//$'\r'/}
        ROLE=${ROLE//$'\r'/}
        USERNAME=${USERNAME//$'\r'/}

        # Skip empty lines
        if [[ -z "$NAME" && -z "$EMAIL" && -z "$ROLE" && -z "$USERNAME" ]]; then
            continue
        fi

        EMAIL_ID=$(generateEmailIdentifier "$EMAIL")

        # Check if the GitHub username is valid; if not, skip to the next entry
        if ! isGitHubUserValid "$USERNAME"; then
            echo "Skipping invalid GitHub username: $USERNAME"
            continue
        fi

        # Create repositories based on the role of the user (Student, TA, or Instructor/Teacher)
        case "$ROLE" in
            Student)
                STUDENTS+=("$EMAIL:$USERNAME")

                REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

                echo "[STUDENT] $NAME"
                echo "  Repository: $REPO_NAME"

                if repoExists "$OUTPUT_FILE" "$REPO_NAME" >/dev/null; then
                    echo "  Status: Already exists. Skipping creation."
                else
                    if createStudentRepo "$NAME" "$EMAIL" "$USERNAME" "$ORGANIZATION" "$ASSIGNMENT" "$CURRENT_TERM" "$TEMPLATE"
                    then
                        echo "  Status: Created"
                        GENERATED_REPO_LINKS+=("$NAME,https://github.com/$ORGANIZATION/$REPO_NAME")
                    else
                        echo "  Status: Failed to create"
                        ((FAILED_REPOS++))
                    fi
                fi

                echo
                ;;

            TA)
                TAS+=("$EMAIL:$USERNAME")

                echo "[TA] $USERNAME"

                if [[ "$CREATE_TA_REPOS" =~ ^[Yy]$ ]]; then

                    REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

                    echo "  Repository: $REPO_NAME"

                    if repoExists "$OUTPUT_FILE" "$REPO_NAME" >/dev/null; then
                        echo "  Status: Already exists. Skipping creation."
                    else
                        if createTARepo "$EMAIL" "$USERNAME" "$ORGANIZATION" "$ASSIGNMENT" "$CURRENT_TERM" "$TEMPLATE"; then
                            echo "  Status: Created"
                        else
                            echo "  Status: Failed to create"
                            ((FAILED_REPOS++))
                        fi
                    fi
                else
                    echo "  Status: Repository not requested"
                fi

                echo
                ;;

            Faculty | Teacher | Instructor)
                echo "[INSTRUCTOR] $USERNAME"
                echo "  No repository needed."
                echo
                ;;

            *)
                echo "Unknown role: $ROLE"
                ;;
        esac

    done < "$CSV_FILE"

    if [[ "$GRANT_TA_ACCESS" =~ ^[Yy]$ ]]; then
        echo "========================================"
        echo "        GRANTING TA ACCESS              "
        echo "========================================"
        echo

        for TA in "${TAS[@]}"
        do
            TA_USERNAME="${TA##*:}"

            for STUDENT in "${STUDENTS[@]}"
            do
                STUDENT_EMAIL="${STUDENT%%:*}"

                grantTAAccess "$TA_USERNAME" "$STUDENT_EMAIL" "$ORGANIZATION" "$ASSIGNMENT" "$CURRENT_TERM"
            done
        done
    fi

    if ! exportRepoLinks "$ASSIGNMENT" "$CURRENT_TERM" "${GENERATED_REPO_LINKS[@]}"; then
        echo "Error: Failed to export repository links."
        return 1
    fi

    if [[ $FAILED_REPOS -gt 0 ]]; then
        echo "Warning: $FAILED_REPOS repositories failed to be created."
        return 1
    fi

    return 0
}

# Checks if the specified GitHub user has pushed to the specified repository before the given deadline
# Inputs:
#		REPO - the repository name (in the format owner/repo)
#		USERNAME - the GitHub username to check for pushes
#		DEADLINE - the deadline timestamp in ISO 8601 format (e.g., 2024-06-30T23:59:59Z)
# Outputs:
#		Prints whether the user has pushed to the repository before the deadline or not
# State Changes:
#		None
checkRepoDueDate() {
    local REPO="$1"
    local USERNAME="$2"
    local DEADLINE="$3"

    local PUSH_DATA
    local PUSH_TIME
    local PUSH_ACTOR
    local PUSH_SHA
    local PUSH_REF
    local LOCAL_PUSH_TIME

    PUSH_DATA=$( gh api \
        "repos/$REPO/activity?activity_type=push" \
        --paginate \
        --jq '.[] | [.timestamp, .actor.login, .after, .ref] | @tsv')

    while IFS=$'\t' read -r PUSH_TIME PUSH_ACTOR PUSH_SHA PUSH_REF; do
        if [[ "$PUSH_ACTOR" != "$USERNAME" ]]; then
            continue
        fi

        if [[ "$PUSH_REF" != "refs/heads/main" ]]; then
            continue
        fi

        LOCAL_PUSH_TIME=$(formatLocalTime "$PUSH_TIME")

        echo "Checking push: $LOCAL_PUSH_TIME"

        if [[ "$PUSH_TIME" < "$DEADLINE" || "$PUSH_TIME" == "$DEADLINE" ]]; then
            echo "GOOD"
            echo "Push time: $LOCAL_PUSH_TIME"
            echo "Accepted SHA: $PUSH_SHA"

            echo "Rolling back to the accepted push..."

            if ! git reset --hard "$PUSH_SHA"; then
                echo "Error: Failed to roll back to the accepted push."
                return 1
            fi
            
            return 0
        fi

        echo "Late push. Checking previous push..."
    done <<< "$PUSH_DATA"

    echo "No push found on or before the deadline."
    return 1
}

# Checks all cloned repositories in the specified directory for pushes before the given deadline
# Inputs:
#		REPO_DIR - Directory containing the cloned repositories
#		DEADLINE - the deadline timestamp in ISO 8601 format (e.g., 2024-06-30T23:59:59Z)
# Outputs:
#		Prints the status of each repository regarding pushes before the deadline
# State Changes:
#		None
checkClonedRepos() {
    local REPO_DIR="$1"
    local DEADLINE="$2"
    local REPO

    if [[ ! -d "$REPO_DIR" ]]; then
        echo "Error: Directory '$REPO_DIR' does not exist." >&2
        return 1
    fi

    for REPO in "$REPO_DIR"/*; do

        if [[ ! -d "$REPO" ]]; then
            continue
        fi

        if [[ ! -d "$REPO/.git" ]]; then
            echo "Warning: '$REPO' is not a Git repository."
            continue
        fi

        echo
        echo "Checking repository: $(basename "$REPO")"

        (
            local GITHUB_REPO
            local USERNAME

            cd "$REPO" || exit 1

            echo "Pulling latest changes..."

            if ! git pull; then
                echo "Error: Failed to pull latest changes for $(basename "$REPO")." >&2
                exit 1
            fi

            # Determine the GitHub repository from the current clone
            GITHUB_REPO=$(gh repo view \
                --json nameWithOwner \
                --jq '.nameWithOwner')

            if [[ -z "$GITHUB_REPO" ]]; then
                echo "Error: Unable to determine GitHub repository."
                exit 1
            fi

            # Look for a student who has accepted their repository invitation.
            # Students receive push access while organization owners have admin access.
            USERNAME=$(gh api \
                "repos/$GITHUB_REPO/collaborators" \
                --jq '.[] |
                    select(.permissions.push == true and .permissions.admin == false) |
                    .login' \
                | head -n 1)

            # If the student has not accepted the invitation yet,
            # look for the pending write invitation instead.
            if [[ -z "$USERNAME" ]]; then
                USERNAME=$(gh api \
                    "repos/$GITHUB_REPO/invitations" \
                    --jq '.[] |
                        select(.permissions == "write") |
                        .invitee.login' \
                    | head -n 1)
            fi

            if [[ -z "$USERNAME" ]]; then
                echo "Warning: Unable to determine student GitHub username."
                exit 1
            fi

            echo "Student: $USERNAME"

            checkRepoDueDate "$GITHUB_REPO" "$USERNAME" "$DEADLINE"
        )
    done
}

# Checks the roster CSV file for missing or pending repository invitations and optionally resends them
# Inputs:
#		CSV_FILE - CSV file containing names, GitHub usernames, and roles
#		ORGANIZATION - GitHub organization
#		ASSIGNMENT - Assignment name
#		CURRENT_TERM - Current academic term
# Outputs:
#		Prints the status of each student's repository invitation and optionally resends missing or pending invitations
# State Changes:
#		Missing or pending invitations may be resent to students
checkRosterInvites() {
    local CSV_FILE="$1"
    local ORGANIZATION="$2"
    local ASSIGNMENT="$3"
    local CURRENT_TERM="$4"

    local NAME
    local EMAIL
    local ROLE
    local USERNAME
    local EMAIL_ID
    local REPO_NAME
    local PENDING_INVITE

    local MISSING_INVITES=()
    local MISSING_NAMES=()

    local PENDING_INVITES=()
    local PENDING_NAMES=()
    local PENDING_IDS=()

    local RESEND
    local i

    echo
    echo "Checking roster invites for $ORGANIZATION..."
    echo

    while IFS=',' read -r NAME EMAIL ROLE USERNAME || [[ -n "$NAME" ]]
    do
        [[ "$NAME" == "Name" ]] && continue

        # Remove carriage returns
        NAME=${NAME//$'\r'/}
        EMAIL=${EMAIL//$'\r'/}
        ROLE=${ROLE//$'\r'/}
        USERNAME=${USERNAME//$'\r'/}

        # Only check students
        [[ "$ROLE" != "Student" ]] && continue

        # Generate the expected repository name
        EMAIL_ID=$(generateEmailIdentifier "$EMAIL")
        REPO_NAME=$(generateRepoName "$ASSIGNMENT" "$EMAIL_ID" "$CURRENT_TERM")

        echo "$NAME ($USERNAME)"
        echo "  Repository: $REPO_NAME"

        # Check if the repository exists
        if ! gh repo view "$ORGANIZATION/$REPO_NAME" >/dev/null 2>&1; then
            echo "  Status: REPOSITORY NOT FOUND"
            echo
            continue
        fi

        # Check if the student has accepted the repository invitation
        if gh api \
            "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$USERNAME" \
            >/dev/null 2>&1
        then
            echo "  Status: ACCEPTED"
            echo
            continue
        fi

        # Check if the student has a pending repository invitation
        PENDING_INVITE=$(gh api \
            "/repos/$ORGANIZATION/$REPO_NAME/invitations" \
            --jq ".[] | select(.invitee.login == \"$USERNAME\") | .id" \
            2>/dev/null)

        if [[ -n "$PENDING_INVITE" ]]; then
            echo "  Status: PENDING INVITATION"

            PENDING_INVITES+=("$REPO_NAME:$USERNAME")
            PENDING_NAMES+=("$NAME")
            PENDING_IDS+=("$PENDING_INVITE")
        else
            echo "  Status: MISSING INVITATION"

            MISSING_INVITES+=("$REPO_NAME:$USERNAME")
            MISSING_NAMES+=("$NAME")
        fi

        echo

    done < "$CSV_FILE"

    # If there are no missing or pending invitations, everyone is good
    if [[ ${#MISSING_INVITES[@]} -eq 0 && ${#PENDING_INVITES[@]} -eq 0 ]]; then
        echo "All students have accepted their repository invitations."
        return 0
    fi

    echo "========================================"
    echo "Invitation Summary"
    echo "========================================"

    # Display missing invitations
    if [[ ${#MISSING_INVITES[@]} -gt 0 ]]; then
        echo
        echo "Missing invitations: ${#MISSING_INVITES[@]}"

        for i in "${!MISSING_INVITES[@]}"
        do
            echo "  ${MISSING_NAMES[$i]}"
        done
    fi

    # Display pending invitations
    if [[ ${#PENDING_INVITES[@]} -gt 0 ]]; then
        echo
        echo "Pending invitations: ${#PENDING_INVITES[@]}"

        for i in "${!PENDING_INVITES[@]}"
        do
            echo "  ${PENDING_NAMES[$i]}"
        done
    fi

    echo
    read -p "Would you like to resend missing and pending invitations? (Y/N) [Y]: " RESEND
    RESEND="${RESEND:-Y}"

    if [[ ! "$RESEND" =~ ^[Yy]$ ]]; then
        echo "No invitations were resent."
        return 0
    fi

    # Send missing invitations
    for i in "${!MISSING_INVITES[@]}"
    do
        REPO_NAME="${MISSING_INVITES[$i]%%:*}"
        USERNAME="${MISSING_INVITES[$i]#*:}"

        echo
        echo "Sending invitation to ${MISSING_NAMES[$i]}..."

        if gh api \
            -X PUT \
            "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$USERNAME" \
            -f permission="push" \
            >/dev/null </dev/null
        then
            echo "  Invitation sent."
        else
            echo "  Error: Failed to send invitation."
        fi
    done

    # Refresh pending invitations
    for i in "${!PENDING_INVITES[@]}"
    do
        REPO_NAME="${PENDING_INVITES[$i]%%:*}"
        USERNAME="${PENDING_INVITES[$i]#*:}"
        PENDING_INVITE="${PENDING_IDS[$i]}"

        echo
        echo "Resending invitation to ${PENDING_NAMES[$i]}..."

        # Delete the existing pending invitation
        if ! gh api \
            -X DELETE \
            "/repos/$ORGANIZATION/$REPO_NAME/invitations/$PENDING_INVITE" \
            >/dev/null </dev/null
        then
            echo "  Error: Failed to remove existing invitation."
            continue
        fi

        # Create a fresh invitation
        if gh api \
            -X PUT \
            "/repos/$ORGANIZATION/$REPO_NAME/collaborators/$USERNAME" \
            -f permission="push" \
            >/dev/null </dev/null
        then
            echo "  Invitation resent."
        else
            echo "  Error: Failed to resend invitation."
        fi
    done

    echo
    echo "Finished processing invitations."
}
