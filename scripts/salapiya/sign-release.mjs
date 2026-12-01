// Writes and signs a release's update manifest. Run it in a local PowerShell
// console, with no transcript, after the release files are built and named:
//
//   node scripts/salapiya/sign-release.mjs --version 0.8.1 --build 21 \
//     --notes <notes.txt> --assets <folder with the release files>
//
// The folder holds Salapiya-X.Y.Z-android.apk, Salapiya-X.Y.Z-android-arm64.apk
// and Salapiya-X.Y.Z-windows-x64-setup.exe (any it doesn't hold are left out
// of the manifest). It writes salapiya-release.json, its signature
// salapiya-release.json.sig and SHA256SUMS.txt into that folder. The private
// key is read from the key folder and opened with the passphrase typed at a
// hidden prompt; the script refuses a key the app doesn't carry.
import {createHash, createPrivateKey, createPublicKey, sign, verify} from 'node:crypto';
import {existsSync, readFileSync, statSync, writeFileSync, createReadStream} from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import {fileURLToPath} from 'node:url';
import {readSecret, terminal} from './secret-prompt.mjs';
import {
  fingerprint,
  privateKeyName,
  publicKeyName,
  rawPublicKey,
  updateKeyFolder,
} from './update-key.mjs';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const appKeyFile = path.join(repo, 'apps/salapiya/lib/app/update_key.dart');

function fail(message) {
  process.stderr.write(`${message}\n`);
  process.exit(1);
}

function option(name) {
  const at = process.argv.indexOf(`--${name}`);
  const value = at < 0 ? undefined : process.argv[at + 1];
  if (value === undefined || value.startsWith('--')) fail(`Missing --${name}.`);
  return value;
}

const version = option('version');
const build = Number(option('build'));
const notesFile = path.resolve(option('notes'));
const folder = path.resolve(option('assets'));
if (!/^\d+\.\d+\.\d+$/.test(version)) fail('--version is X.Y.Z, for example 0.8.1.');
if (!Number.isInteger(build) || build <= 0) fail('--build is a whole number above 0.');
if (!existsSync(notesFile)) fail(`No notes file at ${notesFile}.`);
if (!existsSync(folder) || !statSync(folder).isDirectory()) fail(`No folder at ${folder}.`);

// The key has to be the one the app carries, or nothing it signs would verify.
const publicPem = readFileSync(path.join(updateKeyFolder, publicKeyName), 'utf8');
const publicKey = createPublicKey(publicPem);
const raw = rawPublicKey(publicKey).toString('base64');
const appKey = readFileSync(appKeyFile, 'utf8').match(/salapiyaUpdatePublicKey\s*=\s*'([^']+)'/)?.[1];
if (appKey !== raw) {
  fail(`The key in ${updateKeyFolder} isn't the one in lib/app/update_key.dart. Nothing was signed.`);
}

const expected = [
  [`Salapiya-${version}-android.apk`, 'android', 'universal'],
  [`Salapiya-${version}-android-arm64.apk`, 'android', 'arm64-v8a'],
  [`Salapiya-${version}-windows-x64-setup.exe`, 'windows', 'x64'],
];

const sha256 = (file) =>
  new Promise((resolve, reject) => {
    const hash = createHash('sha256');
    createReadStream(file)
      .on('data', (chunk) => hash.update(chunk))
      .on('error', reject)
      .on('end', () => resolve(hash.digest('hex')));
  });

const assets = [];
for (const [name, platform, abi] of expected) {
  const file = path.join(folder, name);
  if (!existsSync(file)) continue;
  assets.push({name, platform, abi, size: statSync(file).size, sha256: await sha256(file)});
}
if (assets.length === 0) fail(`None of the release files for ${version} are in ${folder}.`);

const notes = readFileSync(notesFile, 'utf8').replace(/\r\n/g, '\n').trim();
const manifest = {
  schema: 1,
  app: 'dev.salapiya.salapiya',
  tag: `salapiya-v${version}`,
  version,
  build,
  published: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
  notes,
  assets,
};
const bytes = Buffer.from(`${JSON.stringify(manifest, null, 2)}\n`, 'utf8');

try {
  terminal();
} catch (error) {
  fail(error.message);
}
process.stdout.write(
  `Signing the manifest for Salapiya ${version} (build ${build}) with ${assets.length} file(s):\n` +
    assets.map((a) => `  ${a.name}  ${a.size} bytes\n`).join('') +
    '\n',
);
let passphrase;
try {
  passphrase = await readSecret('Passphrase for the update key');
} catch (error) {
  fail(error.message);
}
let signature;
try {
  const privateKey = createPrivateKey({
    key: readFileSync(path.join(updateKeyFolder, privateKeyName), 'utf8'),
    format: 'pem',
    passphrase,
  });
  signature = sign(null, bytes, privateKey);
} catch {
  fail("That passphrase doesn't open the update key. Nothing was signed.");
} finally {
  passphrase.fill(0);
}
if (!verify(null, bytes, publicKey, signature)) fail('The signature did not verify. Nothing was written.');

const manifestFile = path.join(folder, 'salapiya-release.json');
writeFileSync(manifestFile, bytes);
writeFileSync(path.join(folder, 'salapiya-release.json.sig'), `${signature.toString('base64')}\n`);
const sums = [];
for (const a of assets) sums.push(`${a.sha256} *${a.name}`);
sums.push(`${createHash('sha256').update(bytes).digest('hex')} *salapiya-release.json`);
writeFileSync(path.join(folder, 'SHA256SUMS.txt'), `${sums.join('\n')}\n`);

process.stdout.write(
  `Wrote salapiya-release.json, salapiya-release.json.sig and SHA256SUMS.txt to:\n  ${folder}\n` +
    `Signed with the key ${fingerprint(Buffer.from(raw, 'base64')).slice(0, 16)}…\n` +
    'Upload every file in that folder to the release, and mark it latest only after the last upload.\n',
);
