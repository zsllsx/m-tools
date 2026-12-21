import { execFileSync, spawn } from 'node:child_process'
import { existsSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const deployScript = 'scripts/deploy.sh'

function fail(message) {
  console.error(`[deploy] 错误：${message}`)
  process.exit(1)
}

function isWslBash(filePath) {
  const normalized = path.resolve(filePath).toLowerCase()
  return normalized.includes('\\windowsapps\\bash.exe') || normalized.endsWith('\\system32\\bash.exe')
}

function resolveOverride(value) {
  if (process.platform === 'win32' && /^\/[a-zA-Z]\//.test(value)) {
    return `${value[1].toUpperCase()}:\\${value.slice(3).replace(/\//g, '\\')}`
  }
  return path.resolve(value)
}

function findBash() {
  const override = process.env.DEPLOY_BASH?.trim()
  if (override) {
    const candidate = resolveOverride(override)
    if (!existsSync(candidate)) fail(`DEPLOY_BASH 指定的文件不存在：${override}`)
    if (process.platform === 'win32' && isWslBash(candidate)) {
      fail(`DEPLOY_BASH 不能指向 WSL 的 bash.exe：${candidate}；请指向 Git for Windows 的 bash.exe`)
    }
    return candidate
  }

  if (process.platform !== 'win32') return 'bash'

  const candidates = []
  try {
    const execPath = execFileSync('git', ['--exec-path'], {
      encoding: 'utf8',
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'ignore']
    }).trim()
    if (execPath) {
      const gitRoot = path.resolve(execPath, '..', '..', '..')
      candidates.push(
        path.join(gitRoot, 'bin', 'bash.exe'),
        path.join(gitRoot, 'usr', 'bin', 'bash.exe')
      )
    }
  } catch {
    // Git 不在 PATH 时继续尝试常见安装目录
  }

  const programDirs = [
    process.env.ProgramFiles,
    process.env['ProgramFiles(x86)'],
    process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, 'Programs')
  ]
  for (const dir of programDirs) {
    if (!dir) continue
    candidates.push(
      path.join(dir, 'Git', 'bin', 'bash.exe'),
      path.join(dir, 'Git', 'usr', 'bin', 'bash.exe')
    )
  }

  const bash = candidates.find((candidate) => existsSync(candidate))
  if (!bash) {
    fail('未找到 Git for Windows 的 bash.exe。请安装 Git for Windows，或设置 DEPLOY_BASH 指向 Git Bash 的 bash.exe')
  }
  return bash
}

const bash = findBash()
const child = spawn(bash, [deployScript, ...process.argv.slice(2)], {
  cwd: repoRoot,
  env: process.env,
  stdio: 'inherit'
})

child.on('error', (error) => {
  fail(`无法启动 bash（${bash}）：${error.message}`)
})
child.on('exit', (code, signal) => {
  if (signal) fail(`部署脚本被信号终止：${signal}`)
  process.exit(code ?? 1)
})
