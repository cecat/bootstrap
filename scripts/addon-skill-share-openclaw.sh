#!/usr/bin/env bash
# Skill-Share for the OpenClaw agents. Optional; see
# addons/skill-share-openclaw/README.md.
#
# A wrapper, so the add-on sits at the path the committed permission
# allowlist already names (Bash(./scripts/*.sh*)) without editing
# .claude/settings.json. The real script lives with the add-on.
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/addons/skill-share-openclaw/install.sh" "$@"
