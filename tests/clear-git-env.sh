#!/bin/bash
# Source before constructing Git fixtures, including when invoked from a hook.
git_local_vars=$(git rev-parse --local-env-vars) || exit 1
while IFS= read -r git_var; do unset "$git_var"; done <<< "$git_local_vars"
unset git_local_vars git_var
