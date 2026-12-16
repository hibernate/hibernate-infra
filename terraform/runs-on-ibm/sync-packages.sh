#!/usr/bin/env bash
set -euo pipefail
shopt -s dotglob nullglob

# Snapshot the top-level packages before enabling deletion in S3.
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
for package in shared/*.deb; do
    if [[ -f "$package" ]]; then
        cp -- "$package" "$staging/"
    fi
done
packages=("$staging"/*.deb)
if (( ${#packages[@]} == 0 )); then
    exit 0
fi

caller=$(aws sts get-caller-identity --query Arn --output text)
if [[ "$caller" != "$DEPLOYMENT_ARN" ]]; then
    echo "Package sync requires the same AWS identity as the Terraform provider." >&2
    exit 1
fi

aws s3api head-bucket --bucket "$PACKAGE_BUCKET" --expected-bucket-owner "$BUCKET_OWNER" >/dev/null

destination="s3://$PACKAGE_BUCKET/"
# Always overwrite matching keys, even for equal-sized files with older timestamps.
aws s3 cp "$staging/" "$destination" --recursive --only-show-errors
aws s3 sync "$staging/" "$destination" --exclude '*' --include '*.deb' --delete --only-show-errors
