#!/usr/bin/env bash
# Shared project placeholder tokens. Source this file:
#   . "$ROOT/tools/lib_tokens.sh"
# Keep token order aligned with bootstrap.sh and scaffold.sh.
# BARE_VARIANTS lists misspellings rejected by the placeholder check.
TOKEN_NAMES=(
	"<PROJECT_NAME>"
	"<BUNDLE_ID>"
	"<AUTHOR_NAME>"
	"<AUTHOR_EMAIL>"
	"<YEAR>"
)
BARE_VARIANTS=(
	"PROJECT_NAME"
	"BUNDLE_ID"
	"AUTHOR_NAME"
	"AUTHOR_EMAIL"
	"project-name"
	"PROJECT NAME"
	"<YEAR"
	"YEAR>"
	"_YEAR"
	"YEAR_"
)
