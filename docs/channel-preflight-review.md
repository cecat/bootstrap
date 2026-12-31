# Fresh-build versus partial channel acceptance

Baseline: PR #19 merge `0b7d1f5`. Source review only; no token/config values,
live requests, channels, build or runtime operations accessed.

Host bootstrap exits 2 for blank required base tokens/user ID, checks extra
name/token pairs and duplicates, and rejects Telegram-rejected tokens.
Unreachable token requests produce a warning, not validated credentials.
Pi's channel contract now distinguishes required fresh-build acceptance from
explicitly partial/recovery tasks. Absent/rejected/unchecked channels remain
unexposed and reported; no successful human round-trip is inferred. Rejection
means no reachable channel, not silently dropping the agent from the roster.

This tightens the written acceptance scope while leaving bootstrap's actual
warning/failure behavior unchanged. It does not run a test, modify a checker
or approve a channel-less base build. Required sender restrictions and the
human-only messaging check remain intact.
