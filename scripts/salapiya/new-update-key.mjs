// Makes the Ed25519 key pair that signs Salapiya's update manifests. Run it
// once, in a local PowerShell console, with no transcript:
//
//   node scripts/salapiya/new-update-key.mjs
//
// It writes salapiya-update-private.pem (PKCS8, encrypted with the passphrase
// typed at the hidden prompt) and salapiya-update-public.pem to the key
// folder, never over a key that's already there, checks the new pair signs
// and verifies, and prints only the public key.
import {
  createPrivateKey,
  createPublicKey,
  generateKeyPairSync,
  randomBytes,
  sign,
  verify,
} from 'node:crypto';
import {existsSync, mkdirSync, writeFileSync} from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import {readNewSecret, terminal} from './secret-prompt.mjs';
import {
  fingerprint,
  insideGitWorkTree,
  privateKeyName,
  publicKeyName,
  rawPublicKey,
  updateKeyFolder,
} from './update-key.mjs';

function fail(message) {
  process.stderr.write(`${message}\n`);
  process.exit(1);
}

const folder = updateKeyFolder;
const privatePath = path.join(folder, privateKeyName);
const publicPath = path.join(folder, publicKeyName);

if (!existsSync(path.dirname(folder))) fail(`The parent folder isn't there: ${path.dirname(folder)}`);
if (insideGitWorkTree(folder)) fail('The key folder is inside a git work tree. Nothing was written.');
if (existsSync(privatePath) || existsSync(publicPath)) {
  fail(`A key is already in ${folder}. Nothing was written: the old key is never replaced by this script.`);
}

try {
  terminal();
} catch (error) {
  fail(error.message);
}

process.stdout.write(
  'This makes the update signing key. The passphrase is asked twice and never shown.\n' +
    'Put it in your password manager. Without it the key cannot sign.\n\n',
);
let passphrase;
try {
  passphrase = await readNewSecret('Passphrase for the private key');
} catch (error) {
  fail(error.message);
}

let publicPem;
try {
  const pair = generateKeyPairSync('ed25519', {
    publicKeyEncoding: {type: 'spki', format: 'pem'},
    privateKeyEncoding: {type: 'pkcs8', format: 'pem', cipher: 'aes-256-cbc', passphrase},
  });
  publicPem = pair.publicKey;
  const privatePem = pair.privateKey;

  // The pair has to work before anything is written: encrypted, opens with
  // the passphrase, and signs what the public key verifies.
  if (!privatePem.startsWith('-----BEGIN ENCRYPTED PRIVATE KEY-----')) {
    throw new Error('The private key did not come out encrypted.');
  }
  let opensWithout = true;
  try {
    createPrivateKey({key: privatePem, format: 'pem'});
  } catch {
    opensWithout = false;
  }
  if (opensWithout) throw new Error('The private key opened without its passphrase.');
  const privateKey = createPrivateKey({key: privatePem, format: 'pem', passphrase});
  const publicKey = createPublicKey(publicPem);
  const message = randomBytes(64);
  const signature = sign(null, message, privateKey);
  if (!verify(null, message, publicKey, signature)) throw new Error('The new pair did not verify.');
  message[0] ^= 1;
  if (verify(null, message, publicKey, signature)) throw new Error('A changed message still verified.');

  mkdirSync(folder, {recursive: true});
  // 'wx' refuses to write over a file that appeared meanwhile.
  writeFileSync(privatePath, privatePem, {flag: 'wx', mode: 0o600});
  writeFileSync(publicPath, publicPem, {flag: 'wx'});
} catch (error) {
  fail(`${error.message} Nothing usable was written; check ${folder} before trying again.`);
} finally {
  passphrase.fill(0);
}

const raw = rawPublicKey(createPublicKey(publicPem));
process.stdout.write(
  `\nWrote ${privateKeyName} and ${publicKeyName} to:\n  ${folder}\n\n` +
    `${publicPem}\n` +
    `Raw public key (base64): ${raw.toString('base64')}\n` +
    `SHA-256 fingerprint:     ${fingerprint(raw)}\n\n` +
    'Next: the passphrase into your password manager, and an offline copy of this folder kept apart from it.\n',
);
