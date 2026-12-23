# A stand-in for `systemctl`, for meelo-test.sh: the status script asks whether
# docker.service is active, and STUB_DOCKER_ACTIVE (yes, the default, or no) answers.
echo "systemctl $*" >>"$STUB_LOG"
[ "$*" = "is-active --quiet docker.service" ] || exit 2
[ "${STUB_DOCKER_ACTIVE:-yes}" = yes ]
