// Menandai folder hasil kompilasi tes sebagai CommonJS agar `node --test`
// tidak memperlakukannya sebagai ES module (package.json utama: type module).
const { mkdirSync, writeFileSync } = require('node:fs')
const { join } = require('node:path')

const outDir = join(__dirname, '..', '.tmp-test')
mkdirSync(outDir, { recursive: true })
writeFileSync(join(outDir, 'package.json'), JSON.stringify({ type: 'commonjs' }))
