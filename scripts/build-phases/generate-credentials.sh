#!/usr/bin/env bash

set -e

DERIVED_PATH=${BUILT_PRODUCTS_DIR}/../DerivedSources
SCRIPT_PATH=${SOURCE_ROOT}/podcasts/Credentials/replace_secrets.rb

CREDS_INPUT_PATH=${SOURCE_ROOT}/podcasts/Credentials/ApiCredentials.tpl
LOCAL_SECRETS_FILE="${SRCROOT}/podcasts/Credentials/LocalApiCredentials.swift"
LOCAL_FIREBASE_PLIST="${SRCROOT}/podcasts/Credentials/mock-GoogleService-Info.plist"
CREDS_OUTPUT_PATH=${DERIVED_PATH}/ApiCredentials.swift

FIREBASE_OUTPUT_PATH=${DERIVED_PATH}/GoogleService-Info.plist
GOOGLE_SIGN_IN_OUTPUT_PATH=${DERIVED_PATH}/GoogleSignInURLSchemes.h

mkdir -p ${DERIVED_PATH}

## Generate the header that Info.plist preprocessing uses to fill in the Google Sign-In URL scheme
##
if [ -f "$GOOGLE_SIGN_IN_SECRETS_PATH" ]; then
    GOOGLE_SIGN_IN_URL_SCHEME=$(tr -d '[:space:]' < "$GOOGLE_SIGN_IN_SECRETS_PATH")
    echo "#define GOOGLE_SIGN_IN_URL_SCHEMES <string>${GOOGLE_SIGN_IN_URL_SCHEME}</string>" > "${GOOGLE_SIGN_IN_OUTPUT_PATH}"
else
    echo "#define GOOGLE_SIGN_IN_URL_SCHEMES" > "${GOOGLE_SIGN_IN_OUTPUT_PATH}"
fi

# If the developer has a local secrets file, use it
if [ -f "$LOCAL_SECRETS_FILE" ]; then
    echo "warning: Using local Secrets from $LOCAL_SECRETS_FILE. If you are an external contributor, this is expected and you can ignore this warning. If you are an internal contributor, make sure to use our shared credentials instead."
    echo "Applying Local Secrets"
    cp -v "$LOCAL_SECRETS_FILE" "${CREDS_OUTPUT_PATH}"
    echo "Copying mock GoogleService-Info.plist"
    echo $(<${LOCAL_FIREBASE_PLIST}) > "${FIREBASE_OUTPUT_PATH}"
    exit 0
fi

## Validate Secrets!
##
if [ ! -f "$CREDENTIALS_JSON_PATH" ]; then
    echo "error: $CREDENTIALS_JSON_PATH not found! Install a8c-secrets from https://github.com/Automattic/a8c-secrets and follow the set up instructions. If already installed, try a8c-secrets decrypt."
    exit 1
else
    echo ">> Loading Secrets from ${CREDENTIALS_JSON_PATH}"

    ## Generate ApiCredentials.swift
    ##
    echo ">> Generating Credentials ${CREDS_OUTPUT_PATH}"
    ruby ${SCRIPT_PATH} -i ${CREDS_INPUT_PATH} -s ${CREDENTIALS_JSON_PATH} > "${CREDS_OUTPUT_PATH}"

    ## Copy private GoogleService-Info.plist
    ##
    echo ">> Copying Firebase Credentials from ${FIREBASE_SECRETS_PATH}"
    echo $(<${FIREBASE_SECRETS_PATH}) > "${FIREBASE_OUTPUT_PATH}"
fi
