#!/usr/bin/env python3
"""Verify the exact uploaded build through the read-only App Store Connect API."""
import base64
from http import HTTPStatus
import json
import os
from pathlib import Path
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature


def base64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def authorization(key):
    now = int(time.time())
    header = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 300, "aud": "appstoreconnect-v1"}
    payload = b".".join(base64url(json.dumps(part, separators=(",", ":")).encode()) for part in (header, claims))
    signature = key.sign(payload, ec.ECDSA(hashes.SHA256()))
    raw_signature = b"".join(number.to_bytes(32, "big") for number in decode_dss_signature(signature))
    return "Bearer " + (payload + b"." + base64url(raw_signature)).decode()


def read(key, path, **query):
    url = "https://api.appstoreconnect.apple.com/v1/" + path
    if query:
        url += "?" + urlencode(query)
    request = Request(url, headers={"Authorization": authorization(key)})
    with urlopen(request, timeout=20) as response:
        return json.load(response)


def build_status(key, bundle, version, number):
    apps = read(key, "apps", **{"filter[bundleId]": bundle})["data"]
    if len(apps) != 1:
        raise SystemExit(f"App Store Connect returned {len(apps)} apps for {bundle}")
    result = read(key, "builds", **{"filter[app]": apps[0]["id"], "filter[version]": number,
                                     "include": "preReleaseVersion"})
    release_versions = {entry["id"]: entry["attributes"]["version"]
                        for entry in result.get("included", []) if entry["type"] == "preReleaseVersions"}
    for build in result["data"]:
        release = build["relationships"]["preReleaseVersion"]["data"]
        if not release or release_versions.get(release["id"]) != version:
            continue
        attrs = build["attributes"]
        processing = attrs["processingState"]
        if attrs["expired"]:
            raise SystemExit(f"App Store Connect build {number} is expired")
        if processing != "VALID":
            return processing, None
        beta = read(key, f'builds/{build["id"]}/buildBetaDetail')["data"]["attributes"]["internalBuildState"]
        return processing, beta
    return "WAITING_FOR_BUILD", None


def verify(key, bundle, version, number, *, timeout=720):
    scheme = os.environ["SCHEME"]
    deadline = time.monotonic() + timeout
    while True:
        try:
            processing, beta = build_status(key, bundle, version, number)
        except HTTPError as error:
            if error.code not in (HTTPStatus.NOT_FOUND, HTTPStatus.TOO_MANY_REQUESTS) and error.code < 500:
                raise SystemExit(f"App Store Connect verification returned HTTP {error.code}") from None
            processing, beta = f"HTTP_{error.code}", None
        except (URLError, TimeoutError):
            processing, beta = "TEMPORARY_NETWORK_ERROR", None
        status = f"{scheme} {version} ({number}) App Store Connect processing={processing}, internal beta={beta or 'pending'}"
        print(status, flush=True)
        if processing == "VALID" and beta == "IN_BETA_TESTING":
            if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
                with Path(summary).open("a") as output:
                    output.write(f"- {status}\n")
            return
        if processing in {"FAILED", "INVALID"} or beta in {"PROCESSING_EXCEPTION", "EXPIRED", "MISSING_EXPORT_COMPLIANCE"}:
            raise SystemExit("App Store Connect reported a build or compliance failure")
        if time.monotonic() >= deadline:
            raise SystemExit("Upload succeeded, but Apple did not confirm internal testing before the verification deadline")
        time.sleep(30)


if __name__ == "__main__":
    key_path, bundle, version, number = sys.argv[1:]
    key = serialization.load_pem_private_key(Path(key_path).read_bytes(), password=None)
    verify(key, bundle, version, number)
