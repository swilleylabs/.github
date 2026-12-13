#!/usr/bin/env bash
# Puts a repository on the factory (docs/factory.md): the settings GitHub can't set for the whole
# organization. Safe to run again. Needs gh with the repo and admin:org scopes.
# Usage: scripts/setup-repo.sh owner/repo
#
# Everything else comes from the organization: the main ruleset (through the factory property this
# script sets), the CLAUDE_CODE_OAUTH_TOKEN secret, the FACTORY_MAINTAINER variable, the Actions
# token settings, security settings, the Claude GitHub App and the default issue and PR templates.
set -euo pipefail

repo="${1:?Usage: scripts/setup-repo.sh owner/repo}"
echo "Configuring $repo"

echo "- labels"
label() { gh label create "$1" --repo "$repo" --color "$2" --description "$3" --force >/dev/null; }
label "agent:plan"      "5319e7" "Maintainer only: the agent posts an implementation plan"
label "agent:ready"     "1d76db" "Maintainer only: the agent implements the issue and opens a PR"
label "agent:fix"       "1d76db" "Maintainer only: the agent addresses your PR comments since the last commit"
label "agent:working"   "fbca04" "An agent run is in progress"
label "review:changes"  "d93f0b" "The reviewer agent found blocking issues"
label "review:passed"   "0e8a16" "The reviewer agent found no blocking issues"
label "human:review"    "b60205" "Waiting for the maintainer"
label "feature"         "a2eeef" "New behaviour"
label "bug"             "d73a4a" "Something is broken"
label "chore"           "cfd3d7" "Maintenance with no behaviour change"
label "standards"       "bfdadc" "Changes the coding standards"

echo "- merge settings: squash only, PR title as the commit, delete merged branches"
gh repo edit "$repo" --enable-squash-merge --enable-merge-commit=false --enable-rebase-merge=false \
  --delete-branch-on-merge --enable-auto-merge=false --enable-wiki=false >/dev/null
gh api -X PATCH "repos/$repo" -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY >/dev/null

echo "- factory property: the organization's 'factory: main' ruleset now applies"
gh api -X PATCH "repos/$repo/properties/values" --input - >/dev/null <<'JSON'
{ "properties": [ { "property_name": "factory", "value": "true" } ] }
JSON

echo "Done. Next, in the repository: copy templates/ (see docs/factory.md), fill in its build"
echo "commands and add a CODEOWNERS file. The ruleset requires a check named 'Build and test'."
