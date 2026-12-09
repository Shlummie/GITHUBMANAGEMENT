#!/usr/bin/env bash
# Rewrites every branch and tag of a staged repository clone:
#   - removes <path-to-remove> from all commits
#   - replaces <old-email> in author/committer fields with <new-name> <new-email>
# Run it only on a disposable clone. It deletes the filter-branch backup refs
# and prunes unreachable objects, so the removed data is gone from that clone.
set -euo pipefail

if [[ $# -ne 5 ]]; then
  echo "usage: Rewrite-History.sh <repository> <path-to-remove> <old-email> <new-name> <new-email>" >&2
  exit 64
fi

repository="$1"
path_to_remove="$2"
export REWRITE_OLD_EMAIL="$3"
export REWRITE_NEW_NAME="$4"
export REWRITE_NEW_EMAIL="$5"
export REWRITE_PATH="$path_to_remove"

cd "$repository"

FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch --force \
  --index-filter 'git rm -r --cached --ignore-unmatch --quiet -- "$REWRITE_PATH"' \
  --env-filter '
if test "$GIT_AUTHOR_EMAIL" = "$REWRITE_OLD_EMAIL"; then
  GIT_AUTHOR_NAME="$REWRITE_NEW_NAME"
  GIT_AUTHOR_EMAIL="$REWRITE_NEW_EMAIL"
  export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL
fi
if test "$GIT_COMMITTER_EMAIL" = "$REWRITE_OLD_EMAIL"; then
  GIT_COMMITTER_NAME="$REWRITE_NEW_NAME"
  GIT_COMMITTER_EMAIL="$REWRITE_NEW_EMAIL"
  export GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
fi
' --tag-name-filter cat -- --all

while IFS= read -r original_ref; do
  [[ -z "$original_ref" ]] || git update-ref -d "$original_ref"
done < <(git for-each-ref --format='%(refname)' refs/original/)

git reflog expire --expire=now --all
git gc --prune=now
