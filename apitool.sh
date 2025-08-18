#!/bin/bash

# API Tool - Postman-like Shell Tester
# A comprehensive API testing tool for the terminal

set -e

# Configuration
SCRIPT_NAME="apitool"
CONFIG_DIR="$HOME/.apitool"
REQUESTS_FILE="$CONFIG_DIR/requests.json"
TEMP_DIR="/tmp/apitool_$$"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Emojis
ROCKET="🚀"
CHECK="✅"
CROSS="❌"
SAVE="💾"
LIST="📋"

# Initialize directories
init_dirs() {
    mkdir -p "$CONFIG_DIR" "$TEMP_DIR"
    [[ -f "$REQUESTS_FILE" ]] || echo '{}' > "$REQUESTS_FILE"
}

# Cleanup function
cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

# Utility functions
print_header() { echo -e "${CYAN}${1}${NC}"; }
print_success() { echo -e "${GREEN}${CHECK} ${1}${NC}"; }
print_error() { echo -e "${RED}${CROSS} ${1}${NC}"; }
print_warning() { echo -e "${YELLOW}${1}${NC}"; }
print_info() { echo -e "${BLUE}${1}${NC}"; }

# Check if jq is available
has_jq() { command -v jq >/dev/null 2>&1; }

# Welcome message
show_welcome() {
    echo
    print_header "${ROCKET} Welcome to API Tool (Shell Edition)"
    print_header "A Postman-like experience in your terminal"
    echo
}

# Show usage
show_usage() {
    echo "Usage:"
    echo "  $SCRIPT_NAME           - Interactive mode"
    echo "  $SCRIPT_NAME run <name> - Run saved request"
    echo "  $SCRIPT_NAME list      - List saved requests"
    echo "  $SCRIPT_NAME delete <name> - Delete saved request"
    echo "  $SCRIPT_NAME help      - Show this help"
    echo
}

# HTTP Methods menu
show_methods_menu() {
    echo "Choose HTTP method:"
    echo "1) GET  2) POST  3) PUT  4) PATCH  5) DELETE"
    echo -n "> "
}

# Get HTTP method from user choice
get_http_method() {
    local choice
    read -r choice
    case $choice in
        1) echo "GET" ;;
        2) echo "POST" ;;
        3) echo "PUT" ;;
        4) echo "PATCH" ;;
        5) echo "DELETE" ;;
        *) print_error "Invalid choice. Please select 1-5."; return 1 ;;
    esac
}

# Get URL from user
get_url() {
    echo "Enter request URL:"
    echo -n "> "
    read -r url
    [[ -z "$url" ]] && { print_error "URL cannot be empty."; return 1; }
    echo "$url"
}

# Get headers from user
get_headers() {
    local headers=()
    echo -n "Add headers? (y/N): "
    read -t 5 -r add_headers || add_headers="n"
    
    if [[ "$add_headers" =~ ^[Yy]$ ]]; then
        local header_count=1
        while true; do
            echo -n "Header $header_count: "
            read -t 10 -r header || break
            [[ -z "$header" ]] && break
            [[ "$header" =~ ^[^:]+:.+ ]] && headers+=("$header") || print_warning "Invalid format! Use 'key:value'"
            ((header_count++))
        done
        ((${#headers[@]} > 0)) && print_info "${#headers[@]} headers added"
    fi
    printf '%s\n' "${headers[@]}"
}

# Get request body
get_body() {
    local method="$1" body=""
    [[ ! "$method" =~ ^(POST|PUT|PATCH)$ ]] && return 0
    
    echo -n "Add request body? (y/N): "
    read -r add_body || add_body="n"
    
    if [[ "$add_body" =~ ^[Yy]$ ]]; then
        echo "Choose body input method:"
        echo "1) Type/paste directly  2) JSON template"
        echo -n "> "
        read -r body_method
        case $body_method in
            1)
                echo "Enter request body (press Ctrl+D when done):"
                body=$(cat 2>/dev/null || echo "")
                ;;
            2)
                echo "Enter JSON (e.g., {\"key\": \"value\", \"number\": 123}):"
                echo -n "> "
                read -r body
                ;;
            *)
                echo "Invalid choice, using direct input:"
                body=$(cat 2>/dev/null || echo "")
                ;;
        esac
        if [[ -n "$body" ]]; then
            print_success "Body added (${#body} characters)"
            if [[ "$body" =~ ^[[:space:]]*[\{\[] ]] && has_jq && echo "$body" | jq . >/dev/null 2>&1; then
                print_success "Valid JSON detected"
            elif [[ "$body" =~ ^[[:space:]]*[\{\[] ]]; then
                print_warning "JSON validation failed - continuing anyway"
            fi
        fi
    fi
    echo "$body"
}

# Pretty print JSON
pretty_print_json() {
    local content="$1"
    has_jq && echo "$content" | jq . >/dev/null 2>&1 && echo "$content" | jq . || echo "$content"
}

# Send HTTP request
send_request() {
    local method="$1" url="$2" body=""
    shift 2
    local headers_array=("$@")
    
    # Extract body if present
    local last_idx=$((${#headers_array[@]} - 1))
    [[ "${headers_array[$last_idx]}" == "BODY:"* ]] && { body="${headers_array[$last_idx]#BODY:}"; unset headers_array[$last_idx]; }
    
    print_success "Sending request..."
    echo
    
    local response_file="$TEMP_DIR/response" status_file="$TEMP_DIR/status" headers_file="$TEMP_DIR/headers"
    local curl_headers=("${headers_array[@]/#/ -H }")
    
    # Execute curl
    if [[ -n "$body" && "$method" =~ ^(POST|PUT|PATCH)$ ]]; then
        curl -s -w "%{http_code}" -X "$method" "${curl_headers[@]}" -d "$body" "$url" -o "$response_file" > "$status_file" 2>/dev/null
    else
        curl -s -w "%{http_code}" -X "$method" "${curl_headers[@]}" "$url" -o "$response_file" > "$status_file" 2>/dev/null
    fi
    
    [[ $? -ne 0 ]] && { print_error "Request failed. Check URL and network."; return 1; }
    
    local status_code=$(cat "$status_file" 2>/dev/null || echo "000")
    local response_body=$(cat "$response_file" 2>/dev/null || echo "")
    
    # Get headers
    curl -s -I -X "$method" "${curl_headers[@]}" "$url" > "$headers_file" 2>/dev/null || true
    
    # Display results
    print_header "Response:"
    if [[ $status_code -ge 200 && $status_code -lt 300 ]]; then
        print_success "Status: $status_code $(get_status_text $status_code)"
    elif [[ $status_code -ge 400 ]]; then
        print_error "Status: $status_code $(get_status_text $status_code)"
    else
        print_warning "Status: $status_code $(get_status_text $status_code)"
    fi
    
    if [[ -s "$headers_file" ]]; then
        echo
        print_info "Headers:"
        grep -v '^HTTP/' "$headers_file" | sed '/^$/d' | sed 's/^/  /'
    fi
    
    [[ -n "$response_body" ]] && { echo; print_info "Body:"; pretty_print_json "$response_body"; }
    echo
}

# Get HTTP status text
get_status_text() {
    case $1 in
        200) echo "OK" ;;
        201) echo "Created" ;;
        204) echo "No Content" ;;
        400) echo "Bad Request" ;;
        401) echo "Unauthorized" ;;
        403) echo "Forbidden" ;;
        404) echo "Not Found" ;;
        500) echo "Internal Server Error" ;;
        *) echo "Unknown" ;;
    esac
}

# Save request to config
save_request() {
    local name="$1" method="$2" url="$3" headers="$4" body="$5"
    
    # Escape JSON data
    headers=$(echo "$headers" | sed 's/"/\\"/g')
    body=$(echo "$body" | sed 's/"/\\"/g')
    
    local request_data=$(cat << EOF
{
    "method": "$method",
    "url": "$url",
    "headers": "$headers",
    "body": "$body",
    "created": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF
)
    
    local temp_file="$TEMP_DIR/requests_temp.json"
    if has_jq; then
        jq --arg name "$name" --argjson data "$request_data" '. + {($name): $data}' "$REQUESTS_FILE" > "$temp_file" 2>/dev/null
        [[ $? -eq 0 ]] && mv "$temp_file" "$REQUESTS_FILE" && print_success "Saved as \"$name\"" || print_error "Failed to save request"
    else
        # Fallback without jq
        {
            echo "# Request: $name"
            echo "METHOD=$method"
            echo "URL=$url"
            echo "HEADERS=$headers"
            echo "BODY=$body"
            echo "---"
        } >> "$CONFIG_DIR/requests_simple.txt"
        print_success "Saved as \"$name\""
    fi
}

# Ask if user wants to save request
ask_save_request() {
    local method="$1" url="$2" headers="$3" body="$4"
    
    echo -n "💾 Save this request? (y/N): "
    read -r save_choice || save_choice="n"
    
    if [[ "$save_choice" =~ ^[Yy]$ ]]; then
        echo -n "Enter a name for this request: "
        read -r request_name
        [[ -n "$request_name" ]] && save_request "$request_name" "$method" "$url" "$headers" "$body" || print_error "Name cannot be empty."
    else
        print_info "Request not saved."
    fi
}

# List saved requests
list_requests() {
    print_header "${LIST} Saved Requests:"
    echo
    if has_jq && [[ -f "$REQUESTS_FILE" ]] && [[ $(jq 'keys | length' "$REQUESTS_FILE" 2>/dev/null || echo "0") -gt 0 ]]; then
        jq -r 'to_entries[] | "  \(.key): \(.value.method) \(.value.url)"' "$REQUESTS_FILE" 2>/dev/null
    elif [[ -f "$CONFIG_DIR/requests_simple.txt" ]]; then
        grep "^# Request:" "$CONFIG_DIR/requests_simple.txt" | sed 's/^# Request: /  /' 2>/dev/null || print_info "No saved requests found."
    else
        print_info "No saved requests found."
    fi
    echo
}

# Run saved request
run_saved_request() {
    local name="$1"
    [[ -z "$name" ]] && { print_error "Request name is required."; return 1; }
    
    if ! has_jq; then
        print_error "jq is required for running saved requests."
        return 1
    fi
    
    local request_data=$(jq -r --arg name "$name" '.[$name]' "$REQUESTS_FILE" 2>/dev/null)
    [[ "$request_data" == "null" || -z "$request_data" ]] && { print_error "Request '$name' not found."; return 1; }
    
    local method=$(echo "$request_data" | jq -r '.method')
    local url=$(echo "$request_data" | jq -r '.url')
    local headers=$(echo "$request_data" | jq -r '.headers')
    local body=$(echo "$request_data" | jq -r '.body')
    
    local headers_array=()
    [[ -n "$headers" && "$headers" != "null" ]] && IFS=$'\n' read -d '' -r -a headers_array < <(echo "$headers" && printf '\0') || true
    [[ -n "$body" && "$body" != "null" ]] && headers_array+=("BODY:$body")
    
    send_request "$method" "$url" "${headers_array[@]}"
}

# Delete saved request
delete_request() {
    local name="$1"
    [[ -z "$name" ]] && { print_error "Request name is required."; return 1; }
    
    if ! has_jq; then
        print_error "jq is required for deleting saved requests."
        return 1
    fi
    
    local temp_file="$TEMP_DIR/requests_temp.json"
    jq --arg name "$name" 'del(.[$name])' "$REQUESTS_FILE" > "$temp_file" 2>/dev/null
    [[ $? -eq 0 ]] && mv "$temp_file" "$REQUESTS_FILE" && print_success "Deleted request: $name" || print_error "Failed to delete request"
}

# Interactive mode
interactive_mode() {
    show_welcome
    
    local method
    while true; do
        show_methods_menu
        method=$(get_http_method) && break
    done
    print_success "Selected method: $method"
    echo
    
    local url
    while true; do
        url=$(get_url) && { print_success "URL: $url"; echo; break; }
    done
    
    local headers headers_array=()
    headers=$(get_headers)
    [[ -n "$headers" ]] && IFS=$'\n' read -d '' -r -a headers_array < <(echo "$headers" && printf '\0') || true
    echo
    
    local body=$(get_body "$method")
    echo
    
    print_header "📋 Request Summary:"
    echo "Method: $method"
    echo "URL: $url"
    echo "Headers: ${#headers_array[@]:-0} added"
    echo "Body: ${body:+Yes (${#body} characters)}"
    echo
    
    echo -n "Send request? (y/N): "
    read -r confirm || confirm="y"
    [[ ! "$confirm" =~ ^[Yy]$ ]] && { print_info "Request cancelled."; return; }
    
    [[ -n "$body" ]] && headers_array+=("BODY:$body")
    send_request "$method" "$url" "${headers_array[@]}"
    ask_save_request "$method" "$url" "$headers" "$body"
}

# Main function
main() {
    init_dirs
    case "${1:-}" in
        run) [[ -n "$2" ]] && run_saved_request "$2" || { print_error "Request name is required."; show_usage; exit 1; } ;;
        list) list_requests ;;
        delete) [[ -n "$2" ]] && delete_request "$2" || { print_error "Request name is required."; show_usage; exit 1; } ;;
        help|-h|--help) show_usage ;;
        "") interactive_mode ;;
        *) print_error "Unknown command: $1"; show_usage; exit 1 ;;
    esac
}

# Run main function
main "$@"