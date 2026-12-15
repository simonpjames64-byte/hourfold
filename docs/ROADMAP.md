# Platform roadmap

## Validate the Chrome prototype

Use consenting test accounts in different time zones. Inspect actual sent and received copies after clicks, keyboard sends, redirects, multi-account switches, replies, pasted content, DST changes and group conversations. Check that no alert, focus change or duplicate send occurs. If a host cannot reliably accept an edit, skip it. Confirm that disabling the extension removes incoming notes. Verify network and storage behavior before release.

## Grow coverage without retaining conversations

Add provider-specific profile fields when exposed, more city aliases with region disambiguation, and language-specific date tests. Investigate local context inference for bare hours only when the evidence distinguishes AM and PM. Keep manual saved zones above estimates. Add an optional local-only diagnostics view using counters without message content.

## Additional clients

Reuse the same conversion cases as a cross-platform contract. Validate additional browser editors individually, then prototype desktop integrations with clearly scoped permissions. Evaluate mobile keyboards, share actions and app-specific integrations per operating system. Document which clients can edit before send and which can only suggest text. Do not promise silent interception across all apps.

## Commercial release

Complete a permission and privacy review, validate accessibility, confirm branding, and test store installation and updates. Keep conversion independent of any future billing service. The MIT license allows commercial reuse of the public code.
