# The files and scripts of dots.meelo (features/media/_nixos/meelo/package.nix)
# against stand-ins: what the compose wrapper resolves to with the real
# docker-compose (no daemon needed: `config` only reads files), and when the
# status script says "up". Needs COMPOSE, STATUS, DEPLOY, ENVDIR and STUB_LOG.
#
# What it cannot show: that the stack starts, which is what a start on a real
# machine, with a project of its own, is for (devlog dots/meelo.md).
set -u

failed=0
fail() {
  echo "FAIL: $*" >&2
  failed=1
}

# ---- the compose file, as the wrapper resolves it ---------------------------
# The `.env` the test provides says TAG=edge, as the real one does.
"$COMPOSE" config --format json >config.json 2>config.err || {
  cat config.err >&2
  fail "the compose wrapper cannot resolve the stack (the override no longer fits the compose file?)"
}
[ "$(jq -r .name config.json)" = meelo ] || fail "the project is not called meelo ($(jq -r .name config.json))"

expected="db front matcher meilisearch mq nginx scanner server transcoder"
got=$(jq -r '.services | keys | join(" ")' config.json)
[ "$got" = "$expected" ] || fail "the stack's services changed: $got (expected $expected). Check what the release added, and whether the override must cover it"

for s in server scanner front matcher; do
  image=$(jq -r ".services.$s.image" config.json)
  [ "$image" = "arthichaud/meelo-$s:v3.13.2" ] || fail "$s runs $image, not the pinned release (a TAG in the .env must lose)"
done

builds=$(jq -r '.services | to_entries[] | select(.value.build != null) | .key' config.json)
[ -z "$builds" ] || fail "built from source instead of pulled: $builds"

# Nothing may come back by itself when Docker starts: it would come back alone.
policies=$(jq -r '.services | to_entries[] | select((.value.restart // "no") != "no") | "\(.key)=\(.value.restart)"' config.json)
[ -z "$policies" ] || fail "restart policies the override does not turn off: $policies"

# The passwords come from the .env in the given directory (the stand-in's
# POSTGRES_USER is "dummyuser"), not from one next to the compose file.
for s in server db; do
  [ "$(jq -r ".services.$s.environment.POSTGRES_USER" config.json)" = dummyuser ] ||
    fail "$s does not read the .env in the given directory"
done

template=$(jq -r '.services.nginx.volumes[] | select(.target == "/etc/nginx/templates/meelo.conf.template") | .source' config.json)
[ "$template" = "$DEPLOY/nginx.conf.template" ] || fail "nginx reads $template, not the pinned release's template"
grep -q '^resolver ' "$DEPLOY/nginx.conf.template" || fail "the pinned nginx template no longer re-resolves its upstreams"

# ---- when the menu says "up" -------------------------------------------------
# status UP_SERVER UP_NGINX EXPECTED_EXIT LABEL; an unset variable is a container
# that does not exist.
check_status() {
  expect=$1
  label=$2
  shift 2
  : >"$STUB_LOG"
  env "$@" "$STATUS" >/dev/null 2>&1
  got=$?
  [ "$got" -eq "$expect" ] || fail "status ($label) exited $got, expected $expect"
}
check_status 0 "healthy server, nginx running" STUB_SERVER="running healthy" STUB_NGINX=running
check_status 1 "server still starting" STUB_SERVER="running starting" STUB_NGINX=running
check_status 1 "server unhealthy" STUB_SERVER="running unhealthy" STUB_NGINX=running
check_status 1 "server stopped" STUB_SERVER="exited " STUB_NGINX=running
check_status 1 "server restarting (the old loop)" STUB_SERVER="restarting " STUB_NGINX=running
check_status 1 "nginx stopped" STUB_SERVER="running healthy" STUB_NGINX=exited
check_status 1 "no server container" STUB_NGINX=running
check_status 1 "no nginx container" STUB_SERVER="running healthy"
check_status 1 "nothing created" STUB_DOCKER_ACTIVE=yes

# Opening the menu must not start a socket-activated Docker: when docker.service
# is not active, docker itself is not asked.
: >"$STUB_LOG"
STUB_DOCKER_ACTIVE=no STUB_SERVER="running healthy" STUB_NGINX=running "$STATUS" >/dev/null 2>&1
[ $? -eq 1 ] || fail "status said up while docker.service is not active"
grep -q '^docker ' "$STUB_LOG" && fail "status called docker although docker.service is not active"

[ "$failed" -eq 0 ] || exit 1
echo "meelo: all checks passed"
