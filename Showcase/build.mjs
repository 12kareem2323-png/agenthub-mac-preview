// Build a single file for a GitHub Pages root or a local double-click.
// Node built-ins only. This script never calls a network service.
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Script } from 'node:vm';
import assert from 'node:assert/strict';

const home = dirname(fileURLToPath(import.meta.url));
const output = resolve(process.argv[2] || join(home,'dist'));
const repo = 'https://github.com/12kareem2323-png/agenthub-mac-preview';
const read = filename=>readFileSync(join(home,filename),'utf8').replace(/\r\n/g,'\n').trimEnd();
const sha = input=>'sha256-'+createHash('sha256').update(input).digest('base64');
const literal = data=>JSON.stringify(data).replaceAll('<','\\u003c').replaceAll('>','\\u003e');
function image(file) {
    const bytes=readFileSync(join(home,'media',file));
    const type=file.endsWith('.svg')?'svg+xml':'png';
    if(type==='svg+xml') assert.doesNotMatch(bytes.toString(),/<script|foreignObject|href="(?!#)|\bon\w+=/i);
    else assert.equal(bytes.readUInt32BE(0),0x89504e47);
    return 'data:image/'+type+';base64,'+bytes.toString('base64');
}
const notes=JSON.parse(read('../Docs/Research/matrix.json')).map(({theme,repository,source,commit,line,symbol,group,status,proposal})=>{
    assert.match(repository,/^[\w.-]+\/[\w.-]+$/);
    assert.match(commit,/^[a-f\d]{40}$/);
    assert.ok(source.startsWith('https://github.com/'+repository+'/blob/'+commit+'/'));
    assert.ok(Number.isSafeInteger(line)&&line>0&&source.endsWith('#L'+line));
    assert.ok(['P1','P2','P3','Design input'].includes(status)&&proposal&&theme);
    return {theme,repository,source,line,symbol,group,status,proposal};
});
assert.equal(new Set(notes.map(n=>n.repository.toLowerCase())).size,220);
assert.equal(new Set(notes.map(n=>n.theme)).size,9);
assert.equal(new Set(notes.map(n=>n.group)).size,15);
const swift=read('../Prototypes/MacPreview/Sources/LocalCompute/ModelPlanner.swift');
const matches=swift.matchAll(/\.init\(id:"([\d.b]+)",size:(\d+),sha256:"[a-f0-9]{64}",\s*minimumGiB:(\d+),budgetMiB:(\d+),recommendedGiB:(\d+)\)/g);
const sizes=Array.from(matches,([,id,size,minimum,budget,ram])=>({id,size:+size,minimum:+minimum,budget:+budget,ram:+ram}));
assert.equal(sizes.length,7,'The model catalogue changed. Review the demo.');
const css=read('theme.css').replaceAll('{{RIDGE}}',image('ridge.svg'));
const scripts=['icons.js','demo.js','local.js','guide.js'].map(read);
for (const code of scripts) {
    assert.doesNotMatch(code,/fetch\s*\(|XMLHttpRequest|WebSocket|localStorage|sessionStorage|document\.cookie|<\/script/i,
        'A demo program uses a network or persistence API');
}
const script=[
    "(()=>{'use strict';",
    'const PHONE_SHOT='+literal(image('phone.png'))+';',
    'const PAD_SHOT='+literal(image('ipad.png'))+';',
    'const NOTES='+literal(notes)+';',
    'const MODEL_PROFILES='+literal(sizes)+';',
    ...scripts,
    '})();'
].join('\n');
new Script(script);
assert.doesNotMatch(script,/<\/script/i,'Unexpected script delimiter');
const policy = "default-src 'none'; base-uri 'none'; form-action 'none'; connect-src 'none'; img-src data:; script-src '"+sha(script)+"'; style-src '"+sha(css)+"'";
const substitutions={CSP:policy,MARK:image('agenthub.svg'),CSS:css,SCRIPT:script,REPO:repo,MAC:image('mac.png')};
const html=read('page.html').replace(/\{\{(\w+)\}\}/g,(_,name)=>{
    assert.ok(Object.hasOwn(substitutions,name),'Unknown placeholder '+name);
    return substitutions[name];
})+'\n';
assert.doesNotMatch(html,/\{\{\w+\}\}|\/Users\/[^/\s]+\/|\/var\/folders|<script\s+src=|<iframe|\sonclick=/i);
const ids=Array.from(read('page.html').matchAll(/\bid="([^"]+)"/g),m=>m[1]);
assert.equal(ids.length,new Set(ids).size);
for(const [,link] of html.matchAll(/href="#([^"]+)"/g)) assert.ok(ids.includes(link),'Missing target '+link);
assert.ok(Buffer.byteLength(html)<3500000,'Compress the screenshots before publishing');
mkdirSync(output,{recursive:true});
writeFileSync(join(output,'index.html'),html);
console.log('Built',join(output,'index.html'),Buffer.byteLength(html),'bytes ·',notes.length,'projects ·',sizes.length,'model profiles');
