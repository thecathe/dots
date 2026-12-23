# A stand-in for `docker`, for meelo-test.sh. It knows one command, the one the
# status script runs: `docker inspect --format FORMAT NAME`. What it prints for
# each container comes from the environment (STUB_SERVER, STUB_NGINX); a container
# whose variable is unset does not exist (exit 1, as the real one does). Every call
# is appended to $STUB_LOG, so that the test can see whether docker was asked at all.
echo "docker $*" >>"$STUB_LOG"
[ "$1" = inspect ] && [ "$2" = --format ] || exit 2
case "$4" in
meelo-server-1) [ -n "${STUB_SERVER+x}" ] && printf '%s\n' "$STUB_SERVER" ;;
meelo-nginx-1) [ -n "${STUB_NGINX+x}" ] && printf '%s\n' "$STUB_NGINX" ;;
*) exit 1 ;;
esac
