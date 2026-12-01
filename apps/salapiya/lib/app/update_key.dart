// The public half of my update signing key (Ed25519), made on 26 November
// 2026 with scripts/salapiya/new-update-key.mjs. The app installs only what a
// manifest signed by the private half lists. The private key never leaves
// E:\My Files\Personal Projects\IMPORTANT_FILES\salapiya-update-key\.
//
// SHA-256 of the raw key:
// 3b91b7296c50b687150b88f3ae1e7dc85eecc5396d49783ed08697b8e32f8b7b
//
// sign-release.mjs refuses to sign unless its key matches this one.

/// The raw 32-byte public key, base64.
const salapiyaUpdatePublicKey = 'Jb49hHSc7AU7+kchQMhGKWMwuofwTNV+h4dXSzgaffI=';
