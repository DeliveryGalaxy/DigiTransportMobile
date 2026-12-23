import { spawn } from 'node:child_process';
import { watch } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const flutterBin = process.platform === 'win32' ? 'flutter.bat' : 'flutter';

const child = spawn(
  flutterBin,
  [
    'run',
    '-d',
    'web-server',
    '--web-hostname',
    '0.0.0.0',
    '--web-port',
    '8090',
  ],
  {
    cwd: root,
    stdio: ['pipe', 'pipe', 'inherit'],
    shell: process.platform === 'win32',
  },
);

let ready = false;
let timer = null;

child.stdout.on('data', (chunk) => {
  const text = chunk.toString();
  process.stdout.write(text);
  if (text.includes('is being served at') || text.includes('Flutter run key commands')) {
    ready = true;
  }
});

function scheduleReload(reason) {
  if (!ready) {
    return;
  }
  clearTimeout(timer);
  timer = setTimeout(() => {
    if (!child.stdin.writable) {
      return;
    }
    console.log(`Hot reload after ${reason}`);
    child.stdin.write('r\n');
  }, 400);
}

for (const folder of ['lib', 'web']) {
  watch(join(root, folder), { recursive: true }, (_event, filename) => {
    scheduleReload(filename || folder);
  });
}

child.on('exit', (code) => {
  process.exit(code ?? 0);
});

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => {
    child.kill(signal);
  });
}
