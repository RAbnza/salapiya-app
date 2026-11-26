// Reads a passphrase at a hidden prompt, showing a * per character typed.
// Only from a real console: a pipe, a
// redirected stdin or Git Bash's mintty (no raw mode) is refused, so the
// passphrase can't come from argv, the environment, a file or a transcript.
// It comes back as a Buffer, which the caller fills with zeros when done.
import process from 'node:process';

export function terminal() {
  const {stdin, stdout} = process;
  if (!stdin.isTTY || !stdout.isTTY || typeof stdin.setRawMode !== 'function') {
    throw new Error(
      'Run this in a local PowerShell or Windows Terminal console. ' +
        'The passphrase is only read from a real console, never from a pipe or a file.',
    );
  }
  return {stdin, stdout};
}

function readHidden(label) {
  const {stdin, stdout} = terminal();
  return new Promise((resolve, reject) => {
    let buffer = Buffer.alloc(256);
    let length = 0;
    const finish = (error) => {
      stdin.removeListener('data', onData);
      stdin.setRawMode(false);
      stdin.pause();
      stdout.write('\n');
      if (error) {
        buffer.fill(0);
        reject(error);
        return;
      }
      const secret = Buffer.from(buffer.subarray(0, length));
      buffer.fill(0);
      resolve(secret);
    };
    const onData = (chunk) => {
      for (let i = 0; i < chunk.length; i++) {
        const byte = chunk[i];
        if (byte === 0x03) return finish(new Error('Cancelled.'));
        if (byte === 0x0d || byte === 0x0a) return finish();
        if (byte === 0x08 || byte === 0x7f) {
          // Backspace: drop a whole UTF-8 character, and its star.
          while (length > 0 && (buffer[length - 1] & 0xc0) === 0x80) length--;
          if (length > 0) {
            length--;
            stdout.write('\b \b');
          }
          continue;
        }
        // Arrow keys and other escape sequences aren't part of a passphrase.
        if (byte === 0x1b) break;
        if (byte < 0x20) continue;
        if (length === buffer.length) {
          const bigger = Buffer.alloc(buffer.length * 2);
          buffer.copy(bigger);
          buffer.fill(0);
          buffer = bigger;
        }
        buffer[length++] = byte;
        // One star per character typed (not per UTF-8 byte), so I can see
        // the keys landed without the passphrase showing.
        if ((byte & 0xc0) !== 0x80) stdout.write('*');
      }
      chunk.fill(0);
    };
    stdout.write(`${label}: `);
    stdin.setRawMode(true);
    stdin.resume();
    stdin.on('data', onData);
  });
}

/// A passphrase that already exists, asked once.
export async function readSecret(label) {
  const secret = await readHidden(label);
  if (secret.length === 0) throw new Error('No passphrase was typed.');
  return secret;
}

/// A new passphrase: asked twice, and at least [minLength] characters.
export async function readNewSecret(label, {minLength = 12} = {}) {
  const first = await readHidden(label);
  // Characters, not bytes, counted without making a string copy of it.
  const characters = first.reduce((n, b) => n + ((b & 0xc0) === 0x80 ? 0 : 1), 0);
  if (characters < minLength) {
    first.fill(0);
    throw new Error(`Use at least ${minLength} characters. Nothing was written.`);
  }
  const second = await readHidden('Type it again');
  const same = first.length === second.length && first.equals(second);
  second.fill(0);
  if (!same) {
    first.fill(0);
    throw new Error("The two didn't match. Nothing was written.");
  }
  return first;
}
