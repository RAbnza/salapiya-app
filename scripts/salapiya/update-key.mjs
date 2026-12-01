// Where the update signing key lives, and what both key scripts need to know
// about it. The folder is outside every repository on purpose.
import {createHash} from 'node:crypto';
import {existsSync} from 'node:fs';
import path from 'node:path';

export const updateKeyFolder = 'E:\\My Files\\Personal Projects\\IMPORTANT_FILES\\salapiya-update-key';
export const privateKeyName = 'salapiya-update-private.pem';
export const publicKeyName = 'salapiya-update-public.pem';

// An Ed25519 SubjectPublicKeyInfo is this 12-byte header and the 32-byte key.
const spkiHeader = Buffer.from('302a300506032b6570032100', 'hex');

/// The raw 32-byte public key the app carries.
export function rawPublicKey(publicKey) {
  const der = publicKey.export({type: 'spki', format: 'der'});
  if (der.length !== 44 || !der.subarray(0, 12).equals(spkiHeader)) {
    throw new Error('That is not an Ed25519 public key.');
  }
  return der.subarray(12);
}

/// The SHA-256 of the raw public key, to compare by eye.
export const fingerprint = (raw) => createHash('sha256').update(raw).digest('hex');

/// Whether [folder] sits inside a git work tree, where a key must never be.
export function insideGitWorkTree(folder) {
  let at = path.resolve(folder);
  for (;;) {
    if (existsSync(path.join(at, '.git'))) return true;
    const up = path.dirname(at);
    if (up === at) return false;
    at = up;
  }
}
