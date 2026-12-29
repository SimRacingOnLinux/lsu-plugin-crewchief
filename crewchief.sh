#!/usr/bin/env bash
#
# CrewChief (https://thecrewchief.org/) plugin for linux-simracing-utils. See
# plugins/example/ for how plugins work.

source "$(lsu helper dep lsu-bash --from "${BASH_SOURCE[0]}")/lsu-common.sh" || exit 1

lsu_plugin_init

CREWCHIEF_DIR="${WINEPREFIX}/drive_c/CrewChiefV4"
CREWCHIEF_GITLAB_PROJECT="mr_belowski%2FCrewChiefV4"
CREWCHIEF_LOG="${LSU_LOGDIR}/cc_install.log"

# The msi is served unversioned, so the tag that was current at install time is
# recorded alongside the install rather than read back out of it.
crewchief_installed_version() {
  local marker="${CREWCHIEF_DIR}/.crewchief-version"

  [[ -f "${CREWCHIEF_DIR}/CrewChiefV4.exe" ]] || return 0

  if [[ -f "$marker" ]]; then
    cat "$marker"
  else
    echo "(unknown version)"
  fi
}

plugin_status() {
  lsu_result installed "$(crewchief_installed_version)"
  lsu_result available "$(gitlab_latest_tag "$CREWCHIEF_GITLAB_PROJECT")"
}

plugin_install() {
  local installed target workdir="${LSU_TMP}/crewchief"

  installed="$(crewchief_installed_version)"
  target="$(gitlab_latest_tag "$CREWCHIEF_GITLAB_PROJECT")"

  lsu_should_install "CrewChief" "$installed" "$target" \
    || lsu_skip "Skipping CrewChief installation"

  lsu_require_dotnet_legacy_set

  if [[ -n "$installed" ]]; then
    lsu_info "Updating CrewChief..."
  else
    lsu_info "Installing CrewChief..."
  fi

  mkdir -p "$workdir"

  # An msi dropped into the install directory is used instead of downloading.
  if [[ -f "${LSU_TARGET_DIR}/CrewChiefV4.msi" ]]; then
    cp "${LSU_TARGET_DIR}/CrewChiefV4.msi" "${workdir}/CrewChiefV4.msi"
  else
    curl -sL --fail \
      -o "${workdir}/CrewChiefV4.msi" \
      -H 'Referer: https://thecrewchief.org' \
      "https://thecrewchief.org/downloads/CrewChiefV4.msi"
  fi

  wine msiexec /i "${workdir}/CrewChiefV4.msi" /qn /l*v "$CREWCHIEF_LOG" \
    INSTALLFOLDER='C:\CrewChiefV4' \
    || true

  if [[ ! -f "${CREWCHIEF_DIR}/CrewChiefV4.exe" ]]; then
    lsu_fail "Installation failed for CrewChief, see ${CREWCHIEF_LOG}"
  fi

  # Without a known tag the marker would keep asserting a version this install
  # can no longer vouch for.
  if [[ -n "$target" ]]; then
    echo "$target" > "${CREWCHIEF_DIR}/.crewchief-version"
  else
    rm -f "${CREWCHIEF_DIR}/.crewchief-version"
  fi

  lsu_result version "$(crewchief_installed_version)"

  if [[ -n "$installed" ]]; then
    lsu_success "CrewChief successfully updated."
  else
    lsu_success "CrewChief successfully installed."
  fi
}

# The msi is uninstalled by the product code Wine lists for it, since the
# msi file itself is not kept.
plugin_remove() {
  local code

  if [[ -z "$(crewchief_installed_version)" ]]; then
    lsu_info "CrewChief is not installed."
  else
    # Wine prints the list on stderr.
    code="$(wine uninstaller --list 2>&1 | tr -d '\r' | grep -i -m1 '|||CrewChief' | cut -d '|' -f 1 || true)"
    [[ -n "$code" ]] \
      || lsu_unsupported "CrewChief has no uninstall entry in the prefix, so it stays. Delete ${CREWCHIEF_DIR} by hand to remove it."

    lsu_info "Uninstalling CrewChief..."
    wine msiexec /x "$code" /qn /l*v "$CREWCHIEF_LOG" > /dev/null 2>&1 || true

    [[ ! -f "${CREWCHIEF_DIR}/CrewChiefV4.exe" ]] \
      || lsu_fail "CrewChief could not be uninstalled. Close CrewChief if it is running and try again, see ${CREWCHIEF_LOG}"

    rm -f "${CREWCHIEF_DIR}/.crewchief-version"
    rmdir "$CREWCHIEF_DIR" 2> /dev/null || true
  fi

  lsu_remove_launchers 'CrewChief'

  lsu_success "CrewChief removed. Its settings and sound packs in your Wine user folder were left in place."
}

lsu_plugin_dispatch "$@"
