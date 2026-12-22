_log() {
  printf "\x1B[2;32m"
  echo "[LOG]" "[$(date)]:" "$*"
  printf "\x1B[0m"
}

_die() {
  printf "\x1B[2;31m"
  echo "[ERROR]" "[$(date +'%Y-%m-%d %H:%M:%S')]:" "$*" >&2
  exit 1
  printf "\x1B[0m"
}

lint() {
  yamllint -c ~/.yamllint .
}

enc() {
  if [[ $# -eq 1 ]]; then
    if [[ -d "$1" ]]; then
      if [[ -f "$1/secrets.yaml.dec" ]]; then
        if ! grep "sops:" "$1/secrets.yaml.dec" &>/dev/null; then
          helm secrets encrypt "$1/secrets.yaml.dec" && mv "$1/secrets.yaml.dec" "$1/secrets.yaml"
        else
          mv "$1/secrets.yaml.dec" "$1/secrets.yaml"
          echo "secrets.yaml.dec is already encrypted"
        fi
      fi
    else
      echo "$1" | tr -d "\n" | base64 -w0
    fi
  elif [[ $# -eq 0 ]]; then
    if [[ -f secrets.yaml.dec ]]; then
      if ! grep "sops:" secrets.yaml.dec &>/dev/null; then
        helm secrets encrypt secrets.yaml.dec && mv secrets.yaml.dec secrets.yaml
      else
        mv secrets.yaml.dec secrets.yaml
        echo "secrets.yaml.dec is already encrypted"
      fi
    fi
  fi
}

dec() {
  if [[ $# -eq 1 ]]; then
    if [[ -d "$1" ]]; then
      if [[ -f "$1/secrets.yaml" ]]; then
        helm secrets decrypt "$1/secrets.yaml"
      fi
    else
      echo "$1" | base64 -d
    fi
  elif [[ $# -eq 0 ]]; then
    helm secrets decrypt secrets.yaml
  fi
}

bz() {
  if [[ $# -eq 0 ]]; then
    _log "Missing arg: plan or apply"
  fi

  if [[ ! -f .bazooka.yaml ]]; then
    _log "Missing bazooka.yml"
  fi

  if [[ $1 == 'plan' ]]; then
    _log "Bazooka plan $(pwd) ❯❯❯"
    _setup=$(yq '.setup[0]' .bazooka.yaml | tr -d '"')
    eval "${_setup}"
    _plan=$(yq '.tasks.plan[]' .bazooka.yaml | tr -d '"')
    while IFS= read -r line; do
      _log "Execute ${line}"
      eval "${line}"
    done <<<"${_plan}"
  elif [[ $1 == 'deploy' ]] || [[ $1 == 'apply' ]]; then
    _log "Bazooka deploy $(pwd) ❯❯❯"
    _setup=$(yq '.setup[0]' .bazooka.yaml | tr -d '"')
    eval "${_setup}"
    _deploy=$(yq '.tasks.deploy[]' .bazooka.yaml | tr -d '"')
    while IFS= read -r line; do
      _log "Execute ${line}"
      eval "${line}"
    done <<<"${_deploy}"
  fi
}

git() {
  if [[ $1 == checkout || $1 == co ]] && [[ $2 == master || $2 == main ]]; then
    command git "$@" && command git pull -pf
  else
    command git "$@"
  fi
}

pi() {
  if [[ $PWD == $HOME/code/work* ]]; then
    [[ -f "$HOME/code/work/.envrc.local" ]] && source "$HOME/code/work/.envrc.local"
    printf "\033[1;35m"
    printf "╔══════════════════════════════════════╗\n"
    printf "║      WORK MODE — Claude Opus         ║\n"
    printf "╚══════════════════════════════════════╝\n"
    printf "\033[0m\n"
    PI_PROFILE=work PI_CODING_AGENT_DIR="$HOME/.pi/profiles/work/agent" \
      command pi --provider anthropic --model "claude-opus-5-5" "$@"
  else
    printf "\033[1;32m"
    printf "╔══════════════════════════════════════╗\n"
    printf "║        PERSONAL — DeepSeekV4         ║\n"
    printf "╚══════════════════════════════════════╝\n"
    printf "\033[0m\n"
    PI_PROFILE=personal PI_CODING_AGENT_DIR="$HOME/.pi/profiles/personal/agent" command pi "$@"
  fi
}

# omp() {
#   case "$PWD" in
#     "$HOME"/code/work|"$HOME"/code/work/*)
#       command omp --profile work --config "$HOME/.omp/minimal.yml" --config "$HOME/.omp/profile-status.yml" "$@"
#       ;;
#     *)
#       command omp --profile personal --config "$HOME/.omp/minimal.yml" --config "$HOME/.omp/profile-status.yml" "$@"
#       ;;
#   esac
# }
