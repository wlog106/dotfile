# devenv-gate CMD [ARGS...]
#
# Run CMD inside the current directory's direnv environment (nix dev shell,
# venv), but only after you have approved the files that environment runs.
#
# Why: direnv and nix-direnv evaluate .envrc and the flake ON THE HOST, outside
# the agent sandbox. The sandboxed agent may edit those files, so any change
# is shown as a diff and needs a "y" before it is loaded.
#
# Without an .envrc in the current directory, CMD just runs as is.

if [ ! -f .envrc ]; then
  exec "$@"
fi

state="${XDG_STATE_HOME:-$HOME/.local/state}/devenv-gate"
key=$(printf '%s' "$PWD" | sha256sum | cut -c1-32)
approved="$state/$key"

work=$(mktemp -d)
mkdir "$work/current"

# Everything that runs on the host before the sandbox starts: .envrc (direnv),
# the flake and its lock (nix-direnv), and any other .nix file it may import.
find . \( -name .git -o -name .direnv -o -name .venv -o -name node_modules -o -name .cache \) -prune \
  -o -type f \( -name '*.nix' -o -name flake.lock -o -name .envrc \) -print0 \
  | xargs -0 -r cp --parents -t "$work/current"

if [ -d "$approved" ] && diff -r -q "$approved" "$work/current" >/dev/null 2>&1; then
  rm -rf "$work"
else
  if [ -d "$approved" ]; then
    ln -s "$approved" "$work/approved"
    echo "devenv-gate: the dev environment of $PWD changed since you approved it." >&2
  else
    mkdir "$work/approved"
    echo "devenv-gate: first run in $PWD." >&2
  fi
  echo "These files run OUTSIDE the sandbox. Review them:" >&2
  echo >&2
  (cd "$work" && diff -ruN approved current) >&2 || true
  echo >&2

  if [ ! -t 0 ]; then
    echo "devenv-gate: not a terminal; run this once interactively to approve." >&2
    rm -rf "$work"
    exit 1
  fi
  read -r -p "Approve and load it? [y/N] " answer
  case "$answer" in
    y | Y | yes) ;;
    *)
      echo "devenv-gate: not approved, nothing was loaded." >&2
      rm -rf "$work"
      exit 1
      ;;
  esac

  # nix-direnv evals its cache (.direnv/*.rc) on the host. Never reuse a copy
  # that something else could have written; rebuild it from the approved files.
  rm -rf ./.direnv
  direnv allow .
  rm -rf "$approved"
  mkdir -p "$state"
  mv "$work/current" "$approved"
  rm -rf "$work"
fi

exec direnv exec "$PWD" "$@"
