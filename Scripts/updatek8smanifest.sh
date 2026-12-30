#!/bin/bash

set -e

cd "$(dirname "$0")/.."

IMAGE_REPOSITORY="$2"
IMAGE_TAG="$3"
DEPLOYMENT="$1"

MANIFEST="k8s-specifications/${DEPLOYMENT}-deployment.yaml"

echo "Updating ${MANIFEST}"
echo "New image: ${IMAGE_REPOSITORY}:${IMAGE_TAG}"

if [ ! -f "$MANIFEST" ]; then
    echo "ERROR: Manifest not found: $MANIFEST"
    exit 1
fi


sed -i "s|image:.*|image: jideazurecicd.azurecr.io/${IMAGE_REPOSITORY}:${IMAGE_TAG}|" "$MANIFEST"

echo "Updated image line:"
grep "image:" "$MANIFEST"

git add "$MANIFEST"
git commit -m "Update ${DEPLOYMENT} image to ${IMAGE_TAG}"
git push origin HEAD:main