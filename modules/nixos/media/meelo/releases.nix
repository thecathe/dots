# The Meelo releases `dots.meelo.version` can name. Meelo is shipped as Docker
# images and a compose file, and the two have to match, so a release here is the
# hash of the two deployment files that upstream keeps at the release's tag
# (docker-compose.prod.yml and nginx.conf.template), which package.nix fetches.
#
# To add a release: take its tag, get the two hashes with
#
#   for f in docker-compose.prod.yml nginx.conf.template; do
#     nix store prefetch-file --json "https://raw.githubusercontent.com/Arthi-chaud/Meelo/<tag>/$f" | jq -r .hash
#   done
#
# add the entry, run `nix run .#check-each -- meelo` (it fails when the new
# compose file has a service the override does not cover), then `meelo pull`
# on the machine before the first start. The first start after a release also
# migrates the database forward; there is no way back to the older release.
#
# Only releases that have been started against the real database belong here.
{
  # 2026-12-23. Its server image carries every database migration the July
  # `edge` build had (v3.11.1 lacks four of them), and its compose file differs
  # from v3.11.1's only by a pinned transcoder (5.2.1, not `master`) and nginx
  # 1.31.3; the nginx template re-resolves its upstreams, which a stack that is
  # stopped and started by hand needs.
  "v3.13.2" = {
    compose = "sha256-ZtqTQjT7IxTaqatCv/YEw9rz2Pdx8VWChoQxcILzGJU=";
    nginx = "sha256-Rayg1daJgJVhvtkU7JnkmhEIt757uvUQ2ZlLCd9M1G8=";
  };
}
