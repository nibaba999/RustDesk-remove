Android release signing key for this private fork.

Kept in the repo on purpose so CI signs every build with the same key
(otherwise each build gets a throwaway key and can't upgrade in place).
Anyone who can read this repository can sign APKs as this app: keep the
repository private. Repository secrets ANDROID_SIGNING_KEY / ANDROID_ALIAS /
ANDROID_KEY_STORE_PASSWORD / ANDROID_KEY_PASSWORD override these files.
