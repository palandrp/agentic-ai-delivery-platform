#!/usr/bin/env bash
# Install/update the Agentic AI Delivery Platform workstation tools on OL9.
# Revision 2: version-first updates and AWS CLI symlink recovery.
set -Eeuo pipefail
umask 077
export LC_ALL=C

log() { printf '\n=== %s ===\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || die 'Run as your normal user, not via sudo.'
# shellcheck disable=SC1091
source /etc/os-release
[[ ${ID:-} == ol && ${VERSION_ID%%.*} == 9 ]] || die 'Oracle Linux 9 required.'
case "$(uname -m)" in
  x86_64) aws_arch=x86_64; leaks_arch=x64 ;;
  aarch64) aws_arch=aarch64; leaks_arch=arm64 ;;
  *) die 'Unsupported architecture' ;;
esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
trap 'printf "ERROR: installation stopped at line %s\n" "$LINENO" >&2' ERR
fetch() { curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 15 --max-time 600 "$1" -o "$2"; }

# Avoid creating a second AWS installation when the current one is nonstandard.
aws_bin=/usr/local/bin
aws_dir=/usr/local/aws-cli
if command -v aws >/dev/null; then
  aws_path=$(type -P aws)
  aws_real=$(readlink -f -- "$aws_path")
  if [[ $aws_real =~ ^(.+)/v2/[^/]+/(dist|bin)/aws$ ]]; then
    aws_dir=${BASH_REMATCH[1]}
    aws_bin=$(dirname -- "$aws_path")
  else
    die "Unrecognized AWS CLI installation at $aws_path ($aws_real). Inspect before migrating."
  fi
fi

# Compare dotted numeric versions without treating leading zeroes as octal.
version_ge() { [[ $(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1) == "$1" ]]; }
aws_version() {
  local output
  output=$("$1" --version 2>&1) || return 1
  [[ $output =~ ^aws-cli/(2\.[0-9]+\.[0-9]+)([[:space:]]|$) ]] || return 1
  printf '%s\n' "${BASH_REMATCH[1]}"
}
# Never replace an unrelated regular file or link. Repair only our install layout.
repair_link() {
  local target=$1 link=$2 old normalized
  if [[ -L $link ]]; then
    old=$(readlink -- "$link")
    [[ $old == "$target" ]] && return 0
    if [[ $old == /* ]]; then normalized=$(realpath -ms -- "$old"); else normalized=$(realpath -ms -- "$(dirname -- "$link")/$old"); fi
    case "$normalized" in "$aws_dir"/v2/*) ;; *) die "Unexpected link $link -> $old; inspect manually" ;; esac
  elif [[ -e $link ]]; then
    die "Refusing to overwrite existing non-symlink $link"
  fi
  if [[ -w $(dirname -- "$link") ]]; then
    ln -sfnT -- "$target" "$link"
  else
    sudo ln -sfnT -- "$target" "$link"
  fi
}
recover_aws() {
  local current="$aws_dir/v2/current" candidate='' v=''
  if [[ -x $current/bin/aws ]]; then
    aws_version "$current/bin/aws" >/dev/null || die "Existing AWS CLI cannot execute: $current/bin/aws"
  elif [[ -d $aws_dir/v2 ]]; then
    # An installer may have left a version directory but no usable current link.
    local d name
    for d in "$aws_dir"/v2/2.*; do
      name=${d##*/}
      [[ $name =~ ^2\.[0-9]+\.[0-9]+$ && -x $d/bin/aws ]] || continue
      if [[ -z $v ]] || version_ge "$name" "$v"; then candidate=$d; v=$name; fi
    done
    [[ -n $candidate ]] || return 0
    [[ $(aws_version "$candidate/bin/aws") == "$v" ]] || die 'Existing AWS version directory failed validation'
    repair_link "$candidate" "$current"
  else
    return 0
  fi
  [[ -x $current/bin/aws ]] || die 'AWS current binary is still unavailable'
  [[ -d $aws_bin ]] || die "AWS bin directory does not exist: $aws_bin"
  repair_link "$current/bin/aws" "$aws_bin/aws"
  if [[ -x $current/bin/aws_completer ]]; then
    repair_link "$current/bin/aws_completer" "$aws_bin/aws_completer"
  fi
  hash -r
  command -v aws >/dev/null || die "AWS CLI exists at $aws_bin/aws but is not on PATH; add $aws_bin to your shell PATH and rerun"
  [[ $(readlink -f -- "$(type -P aws)") == $(readlink -f -- "$current/bin/aws") ]] || die 'Another AWS CLI shadows the repaired installation on PATH'
}

log 'Recover existing AWS CLI entry points (if needed)'
sudo -v
recover_aws

log 'Current versions'
for tool in terraform gh trivy gitleaks aws; do
  if command -v "$tool" >/dev/null; then
    case "$tool" in
      terraform|gitleaks) "$tool" version ;;
      *) "$tool" --version ;;
    esac
  else
    printf '%s: not installed\n' "$tool"
  fi
done

log 'Install download and verification dependencies'
sudo dnf -y install ca-certificates curl jq tar gzip unzip gnupg2

log 'Configure official stable RPM repositories'
fetch https://rpm.releases.hashicorp.com/RHEL/hashicorp.repo "$work/hashicorp.repo"
fetch https://cli.github.com/packages/rpm/gh-cli.repo "$work/gh-cli.repo"
cat > "$work/trivy.repo" <<'REPO'
[trivy]
name=Trivy repository
baseurl=https://aquasecurity.github.io/trivy-repo/rpm/releases/$basearch/
gpgcheck=1
enabled=1
gpgkey=https://aquasecurity.github.io/trivy-repo/rpm/public.key
REPO
# Ensure the expected stable stanzas exist; force signature checking during installs.
for pair in hashicorp:hashicorp gh-cli:gh-cli trivy:trivy; do
  file=${pair%:*}; repo=${pair#*:}
  grep -Fxq "[$repo]" "$work/$file.repo" || die "Unexpected repository layout: $file"
  sudo install -m 0644 "$work/$file.repo" "/etc/yum.repos.d/$file.repo"
done

install_rpm() {
  local package=$1 repo=$2 action=install
  if rpm -q "$package" >/dev/null 2>&1; then action=upgrade; fi
  log "$package: $action from $repo"
  sudo dnf --refresh -y --disablerepo='*' --enablerepo="$repo" \
    --setopt="$repo.gpgcheck=1" --setopt="$repo.sslverify=1" \
    "$action" "$package"
}
install_rpm terraform hashicorp
install_rpm gh gh-cli
install_rpm trivy trivy

log 'Gitleaks: resolve latest stable upstream release'
fetch https://api.github.com/repos/gitleaks/gitleaks/releases/latest "$work/gitleaks-release.json"
tag=$(jq -er 'select(.draft == false and .prerelease == false) | .tag_name' "$work/gitleaks-release.json")
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Unexpected Gitleaks tag: $tag"
version=${tag#v}
installed_leaks=''
if command -v gitleaks >/dev/null; then
  installed_leaks=$(gitleaks version)
fi
if [[ $installed_leaks =~ ^v?([0-9]+\.[0-9]+\.[0-9]+)$ ]] && version_ge "${BASH_REMATCH[1]}" "$version"; then
  printf 'Gitleaks %s already current (upstream %s); skipping archive download.\n' "$installed_leaks" "$version"
else
  asset="gitleaks_${version}_linux_${leaks_arch}.tar.gz"
  checksums="gitleaks_${version}_checksums.txt"
  release="https://github.com/gitleaks/gitleaks/releases/download/$tag"
  fetch "$release/$asset" "$work/$asset"
  fetch "$release/$checksums" "$work/$checksums"
  # Check only the exact selected asset; reject absent/duplicate/malformed entries.
  awk -v name="$asset" '($2 == name || $2 == "*" name) {print $1 "  " name; n++} END {if (n != 1) exit 1}' \
    "$work/$checksums" > "$work/gitleaks.sha256"
  (cd "$work" && sha256sum --strict --check gitleaks.sha256)
  # Extract only the executable, without honoring arbitrary archive paths.
  tar -xOzf "$work/$asset" gitleaks > "$work/gitleaks"
  chmod 0755 "$work/gitleaks"
  "$work/gitleaks" version
  sudo install -m 0755 "$work/gitleaks" /usr/local/bin/gitleaks
fi

log 'AWS CLI v2: check latest stable version (no ZIP download)'
fetch https://raw.githubusercontent.com/aws/aws-cli/v2/CHANGELOG.rst "$work/aws-changelog.rst"
aws_latest=$(awk '/^2\.[0-9]+\.[0-9]+$/ && !found { print; found=1 }' "$work/aws-changelog.rst")
[[ $aws_latest =~ ^2\.[0-9]+\.[0-9]+$ ]] || die 'Could not resolve latest AWS CLI v2 version'
aws_installed=''
if command -v aws >/dev/null; then
  aws_installed=$(aws_version "$(type -P aws)") || die 'Unable to determine installed AWS CLI v2 version'
fi
if [[ -n $aws_installed ]] && version_ge "$aws_installed" "$aws_latest"; then
  printf 'AWS CLI %s already current (upstream %s); skipping ZIP download.\n' "$aws_installed" "$aws_latest"
else
log 'AWS CLI v2: download signed official installer'
aws_url="https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}-${aws_latest}.zip"
fetch "$aws_url" "$work/awscliv2.zip"
fetch "$aws_url.sig" "$work/awscliv2.zip.sig"
# AWS CLI Team public key from the official AWS installation guide.
cat > "$work/aws-cli.asc" <<'KEY'
-----BEGIN PGP PUBLIC KEY BLOCK-----

mQINBF2Cr7UBEADJZHcgusOJl7ENSyumXh85z0TRV0xJorM2B/JL0kHOyigQluUG
ZMLhENaG0bYatdrKP+3H91lvK050pXwnO/R7fB/FSTouki4ciIx5OuLlnJZIxSzx
PqGl0mkxImLNbGWoi6Lto0LYxqHN2iQtzlwTVmq9733zd3XfcXrZ3+LblHAgEt5G
TfNxEKJ8soPLyWmwDH6HWCnjZ/aIQRBTIQ05uVeEoYxSh6wOai7ss/KveoSNBbYz
gbdzoqI2Y8cgH2nbfgp3DSasaLZEdCSsIsK1u05CinE7k2qZ7KgKAUIcT/cR/grk
C6VwsnDU0OUCideXcQ8WeHutqvgZH1JgKDbznoIzeQHJD238GEu+eKhRHcz8/jeG
94zkcgJOz3KbZGYMiTh277Fvj9zzvZsbMBCedV1BTg3TqgvdX4bdkhf5cH+7NtWO
lrFj6UwAsGukBTAOxC0l/dnSmZhJ7Z1KmEWilro/gOrjtOxqRQutlIqG22TaqoPG
fYVN+en3Zwbt97kcgZDwqbuykNt64oZWc4XKCa3mprEGC3IbJTBFqglXmZ7l9ywG
EEUJYOlb2XrSuPWml39beWdKM8kzr1OjnlOm6+lpTRCBfo0wa9F8YZRhHPAkwKkX
XDeOGpWRj4ohOx0d2GWkyV5xyN14p2tQOCdOODmz80yUTgRpPVQUtOEhXQARAQAB
tCFBV1MgQ0xJIFRlYW0gPGF3cy1jbGlAYW1hem9uLmNvbT6JAlQEEwEIAD4CGwMF
CwkIBwIGFQoJCAsCBBYCAwECHgECF4AWIQT7Xbd/1cEYuAURraimMQrMRnJHXAUC
akV0ygUJDqP4lQAKCRCmMQrMRnJHXFHjD/9eyZLYcKuQOlLvtqSDtUBiEZf6ZZjM
i3ygYH8rJNtuToUH+HvSpe819urJCquXhDrlK6N+aqW0hCLtNABJG/vsafIgvIYJ
hSGgpgtNnQyMV1jViRWqPjbouw8OkYKBThUfT1i2Y+wn58ifs6ODBCmTexWtXspA
Si+Gt49xDOW0APmbOPnI+a4HJW6tVEo6MWS0WjzpiBayR3d1A4pt4YrPfSdDgpLo
h2SLQqlRqvvVZJaWBjhkErNFpfsBA06sDcPEOb0G8LBUbR4WOcdvhe5LubJbZuxC
AG9kNPCVeQP1ixwjgjXKysaxeQ6rv0VzIQgRp6tLVLWhy6AKDNvLjFSsmXZ1Wl08
Y/RlOHXlzLuQMRE6sR1wOdRxc9TsrNWTGiBK65cvSWOy03JeBkQQ8pesqltiyxI9
U21kkgiXtTSKNGfKK8pO27D81YANhRqPK7iTp6kuFiY2WtOg90KTMNlIT+Ff85Y2
b1rHj6Z0SrCkJujhWk3IBPic/wJgz01LEc/OAdUPlby90RJZcIBhSlWhT7mXnXIO
c0HWlNQrns2s3CTyYwZSiSlYe9ApeLwhjDo8NhbFuCAy61l6O5UsR4AfZxx/rGKv
2wFb1/RN/P4gNe6vmxZAPjR0AQcwD3tc2McimOLr/22kmPz8IH3I0X7WoSFr0Biz
E91G7bb0hOb/cA==
=knv7
-----END PGP PUBLIC KEY BLOCK-----
KEY
mkdir -m 0700 "$work/gnupg"
gpg_local() { gpg --homedir "$work/gnupg" --batch --no-tty "$@"; }
fingerprint=$(gpg_local --with-colons --show-keys "$work/aws-cli.asc" | awk -F: '$1=="fpr" {print $10; exit}')
[[ $fingerprint == FB5DB77FD5C118B80511ADA8A6310ACC4672475C ]] || die 'AWS signing key fingerprint mismatch'
gpg_local --import "$work/aws-cli.asc"
gpg_local --verify "$work/awscliv2.zip.sig" "$work/awscliv2.zip"
unzip -q "$work/awscliv2.zip" -d "$work"
[[ $(aws_version "$work/aws/dist/aws") == "$aws_latest" ]] || die "Downloaded installer version mismatch"
# Reuse the current install and bin directories; do not touch ~/.aws.
args=(--install-dir "$aws_dir" --bin-dir "$aws_bin")
if [[ -d $aws_dir/v2/current ]]; then args+=(--update); fi
log "AWS CLI install/update: $aws_dir -> $aws_bin"
if [[ -w $(dirname "$aws_dir") && -w $aws_bin && ( ! -e $aws_dir || -w $aws_dir ) ]]; then
  "$work/aws/install" "${args[@]}"
else
  sudo "$work/aws/install" "${args[@]}"
fi

recover_aws
fi

log 'Installed versions and executable paths'
hash -r
for tool in terraform gh trivy gitleaks aws; do
  tool_path=$(command -v "$tool") || die "$tool is not available on PATH"
  printf '\n%s: %s\n' "$tool" "$tool_path"
  case "$tool" in
    terraform|gitleaks) "$tool" version ;;
    *) "$tool" --version ;;
  esac
done
printf '\nSUCCESS: workstation tooling installed/updated. No AWS API calls were made.\n'
