#!/usr/bin/env bash
# ghostty-panel-ctl.sh — Panel differentiation for Ghostty terminal
#
# Source this file in your .bashrc or .zshrc:
#   source /path/to/ghostty-panel-ctl.sh
#
# Optional: enable auto-color on every cd:
#   export GHOSTTY_PANEL_AUTO=1
#   source /path/to/ghostty-panel-ctl.sh

# --- Core functions ---

# Set the terminal/tab title via OSC 2
panel-title() {
  if [[ -z "$1" ]]; then
    echo "Usage: panel-title <name>" >&2
    return 1
  fi
  printf '\e]2;%s\a' "$*"
}

# Set background color via OSC 11
# Accepts hex (#RRGGBB or RRGGBB) or X11 rgb:RR/GG/BB format
panel-bg() {
  if [[ -z "$1" ]]; then
    echo "Usage: panel-bg <color>  (e.g. '#1a2332' or 'rgb:1a/23/32')" >&2
    return 1
  fi
  local color
  color=$(_panel_ctl_normalize_color "$1") || return 1
  printf '\e]11;%s\a' "$color"
}

# Set foreground color via OSC 10
panel-fg() {
  if [[ -z "$1" ]]; then
    echo "Usage: panel-fg <color>  (e.g. '#ffffff' or 'rgb:ff/ff/ff')" >&2
    return 1
  fi
  local color
  color=$(_panel_ctl_normalize_color "$1") || return 1
  printf '\e]10;%s\a' "$color"
}

# Set cursor color via OSC 12
panel-cursor() {
  if [[ -z "$1" ]]; then
    echo "Usage: panel-cursor <color>" >&2
    return 1
  fi
  local color
  color=$(_panel_ctl_normalize_color "$1") || return 1
  printf '\e]12;%s\a' "$color"
}

# Reset colors and title back to Ghostty defaults
panel-reset() {
  printf '\e]110\a'  # reset foreground
  printf '\e]111\a'  # reset background
  printf '\e]112\a'  # reset cursor color
  printf '\e]2;\a'   # reset title (empty string)
}

# --- Color presets ---

# Apply a named color preset
panel-color() {
  local preset="$1"
  case "$preset" in
    dev)
      panel-bg "#0d1b2a"  # dark blue tint
      panel-title "DEV: $(basename "$PWD")"
      ;;
    staging)
      panel-bg "#1a1a0e"  # dark yellow/amber tint
      panel-title "STAGING: $(basename "$PWD")"
      ;;
    prod)
      panel-bg "#2a0d0d"  # dark red tint
      panel-title "PROD: $(basename "$PWD")"
      ;;
    test)
      panel-bg "#0d2a0d"  # dark green tint
      panel-title "TEST: $(basename "$PWD")"
      ;;
    ssh)
      panel-bg "#1a0d2a"  # dark purple tint
      panel-title "SSH: $(basename "$PWD")"
      ;;
    *)
      echo "Usage: panel-color <preset>" >&2
      echo "Available presets: dev, staging, prod, test, ssh" >&2
      return 1
      ;;
  esac
}

# --- Auto-color based on directory ---

# Generates a subtle, distinct background color by hashing the directory path.
# The color is a dark tint so text remains readable.
panel-auto() {
  local dir="${1:-$PWD}"
  local title
  title="$(basename "$dir")"

  # Hash the directory path to get a consistent number
  local hash
  hash=$(_panel_ctl_hash "$dir")

  # Generate a subtle background tint from the hash.
  # We keep values low (dark) so text stays readable.
  # Hue varies, saturation is low, lightness is very low.
  local r g b
  r=$(( (hash % 30) + 8 ))         # 8-37
  g=$(( ((hash / 30) % 30) + 8 ))  # 8-37
  b=$(( ((hash / 900) % 30) + 8 )) # 8-37

  # Boost one channel slightly based on hash to create more color variety
  local channel=$(( hash % 3 ))
  case $channel in
    0) r=$(( r + 15 )) ;;
    1) g=$(( g + 15 )) ;;
    2) b=$(( b + 15 )) ;;
  esac

  local hex
  hex=$(printf '#%02x%02x%02x' "$r" "$g" "$b")

  panel-bg "$hex"
  panel-title "$title"
}

# --- Internal helpers ---

# Normalize color input to rgb:RR/GG/BB format expected by OSC
_panel_ctl_normalize_color() {
  local input="$1"
  # Already in rgb: format
  if [[ "$input" == rgb:* ]]; then
    echo "$input"
    return 0
  fi
  # Strip leading #
  input="${input#\#}"
  # Validate hex
  if [[ ! "$input" =~ ^[0-9a-fA-F]{6}$ ]]; then
    echo "Invalid color: $1 (expected #RRGGBB or rgb:RR/GG/BB)" >&2
    return 1
  fi
  echo "rgb:${input:0:2}/${input:2:2}/${input:4:2}"
}

# Simple string hash (portable, no external deps)
_panel_ctl_hash() {
  local str="$1"
  local hash=5381
  local i
  for (( i=0; i<${#str}; i++ )); do
    local c
    c=$(printf '%d' "'${str:$i:1}")
    hash=$(( ((hash << 5) + hash + c) & 0x7FFFFFFF ))
  done
  echo "$hash"
}

# --- Auto-mode: hook into cd ---

_panel_ctl_on_directory_change() {
  if [[ "${GHOSTTY_PANEL_AUTO:-0}" == "1" ]]; then
    panel-auto
  fi
}

# Install hooks based on shell
if [[ "${GHOSTTY_PANEL_AUTO:-0}" == "1" ]]; then
  if [[ -n "$ZSH_VERSION" ]]; then
    # Zsh: use chpwd hook
    autoload -Uz add-zsh-hook 2>/dev/null
    if typeset -f add-zsh-hook > /dev/null 2>&1; then
      add-zsh-hook chpwd _panel_ctl_on_directory_change
    fi
  elif [[ -n "$BASH_VERSION" ]]; then
    # Bash: wrap cd, pushd, popd
    _panel_ctl_original_cd="$(builtin type -t cd 2>/dev/null)"
    cd() {
      builtin cd "$@" && _panel_ctl_on_directory_change
    }
    pushd() {
      builtin pushd "$@" && _panel_ctl_on_directory_change
    }
    popd() {
      builtin popd "$@" && _panel_ctl_on_directory_change
    }
  fi

  # Run once on source to set initial state
  _panel_ctl_on_directory_change
fi
