#!/usr/bin/env bats
# Tests for auth_k8s_audience: tokens must be for the configured audience

RELEASE_AUDIENCE="mariadb-audience"

setup_file() {
    load test_helper
    wait_for_mariadb

    helm_install "$RELEASE_AUDIENCE" --set auth_k8s.audience=mariadb
}

teardown_file() {
    load test_helper
    helm_uninstall "$RELEASE_AUDIENCE"
}

setup() {
    load test_helper
}

# Create a token for user1 with the given audience
token_for_audience() {
    kubectl create token user1 -n "$NAMESPACE" --context "$KUBE_CONTEXT" --audience "$1"
}

# Run a query against the audience release from client-user1 with a token
mysql_audience() {
    local token="$1"
    local query="$2"
    kexec_user1 "mysql -h $RELEASE_AUDIENCE -u '$NAMESPACE/user1' -p'$token' -e '$query'"
}

@test "audience: auth_k8s_audience is set" {
    run mysql_root_on "$RELEASE_AUDIENCE" "SHOW GLOBAL VARIABLES LIKE 'auth_k8s_audience'"
    [[ "$status" -eq 0 ]]
    [[ "$output" == *"mariadb"* ]]
}

@test "audience: token for the audience is accepted" {
    run mysql_audience "$(token_for_audience mariadb)" "SELECT USER()"
    [[ "$status" -eq 0 ]]
    [[ "$output" == *"mariadb-auth-test/user1"* ]]
}

@test "audience: pod's default token (API server audience) is rejected" {
    run mysql_query_host "$RELEASE_AUDIENCE" "$NAMESPACE/user1" "SELECT 1"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"Access denied"* ]]
}

@test "audience: token for another audience is rejected" {
    run mysql_audience "$(token_for_audience other)" "SELECT 1"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"Access denied"* ]]
}

@test "audience: token for the audience is rejected without auth_k8s_audience" {
    run mysql_with_token "user1" "$NAMESPACE/user1" "$(token_for_audience mariadb)" "SELECT 1"
    [[ "$status" -ne 0 ]]
    [[ "$output" == *"Access denied"* ]]
}
