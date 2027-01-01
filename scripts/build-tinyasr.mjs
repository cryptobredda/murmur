import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Only fetch the code and headers. Upstream also has over a gigabyte of model weights.
const revision = 'caecfc07cc1ebc5cc13337642ae7641c56455a6d';
const [sdk, output] = process.argv.slice(2).map(value => path.resolve(value));
const source = path.join(output, 'source');
const project = fileURLToPath(new URL('../', import.meta.url));
mkdirSync(source, {recursive:true});
const run = (command, args) => execFileSync(command, args, {cwd:source, stdio:'inherit'});
const git = (...args) => run('git', ['-c', 'credential.helper=', ...args]);
if (!existsSync(path.join(source, '.git'))) {
  git('init', '-q');
  git('remote', 'add', 'origin', 'https://github.com/dkaraush/tinyasr.git');
  git('sparse-checkout', 'set', '--cone', 'src', 'include');
}
if (!existsSync(path.join(source, 'Cargo.toml')) ||
    execFileSync('git', ['rev-parse','HEAD'], {cwd:source,encoding:'utf8'}).trim() !== revision) {
  git('fetch', '--depth=1', '--filter=blob:none', 'origin', revision);
  git('checkout', '--detach', revision);
}
const target = 'aarch64-linux-android';
const build = path.join(output, 'rust');
run('cargo', ['build', '--offline', '--release', '--features', 'c-api', '--target', target, '--target-dir', build]);
const prebuilt = path.join(sdk, 'ndk', '28.2.13676358', 'toolchains', 'llvm', 'prebuilt');
const clang = path.join(prebuilt, readdirSync(prebuilt).find(name=>name.endsWith('-x86_64')), 'bin',
  process.platform === 'win32' ? 'clang.exe' : 'clang');
const libs = path.join(output, 'jniLibs', 'arm64-v8a');
const notices = path.join(output, 'assets', 'licenses', 'tinyasr');
mkdirSync(libs, {recursive:true});
mkdirSync(notices, {recursive:true});
run(clang, ['--target=aarch64-linux-android26', '-std=c11', '-O2', '-fPIC', '-shared', '-fvisibility=hidden',
  '-Wl,-z,defs,-z,max-page-size=16384,--exclude-libs,ALL,--gc-sections,-soname,libmurmur_tinyasr.so',
  '-Iinclude', path.join(project,'android/app/src/main/cpp/tinyasr-jni.c'),
  path.join(build, target, 'release', 'libtinyasr.a'), '-ldl', '-lm', '-llog', '-o', path.join(libs, 'libmurmur_tinyasr.so')]);
copyFileSync(path.join(source, 'LICENSE'), path.join(notices, 'TINYASR-LICENSE'));
