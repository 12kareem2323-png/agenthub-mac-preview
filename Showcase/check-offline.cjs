'use strict';
const assert = require('node:assert/strict');
const {resolve,join} = require('node:path');
const {pathToFileURL} = require('node:url');
const {readFileSync} = require('node:fs');
const {chromium,webkit} = require('playwright');
const [folder,engine='webkit']=process.argv.slice(2);
assert(folder && ['chrome','webkit'].includes(engine),'Usage: node Showcase/check-offline.cjs <folder> chrome|webkit');

async function check() {
    const root=resolve(folder);
    const browser=engine==='webkit' ? await webkit.launch({headless:true})
        : await chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking']});
    try {
        const page=await browser.newPage({offline:true, viewport:{width:390,height:844}});
        page.setDefaultTimeout(35000);
        const problems=[];
        page.on('pageerror',e=>problems.push(e.message));
        page.on('request',r=>{ if(!/^(file|data|blob|about):/.test(r.url())) problems.push(new URL(r.url()).origin); });
        page.on('console',msg=>{ if(msg.type()==='error') problems.push(msg.text().replace(/file:\/\/\S+/g,'[local file]').slice(0,175)); });
        const home=pathToFileURL(join(root,'index.html')).href;
        await page.goto(home);
        const link = page.locator('a[href="Showcase/tour/GettingStarted.pdf"]');
        assert(await link.isVisible());
        assert.equal(readFileSync(join(root,await link.getAttribute('href'))).subarray(0,5).toString(),'%PDF-');
        await page.locator('a[href="Showcase/tour/index.html"]').click();
        await page.waitForURL(pathToFileURL(join(root,'Showcase','tour','index.html')).href);
        const film=page.locator('video');
        await page.waitForFunction(()=>document.querySelector('video').duration===52);
        await film.evaluate(v=>{v.muted=true;v.querySelector('track').track.mode='showing';});
        await page.waitForFunction(()=>document.querySelector('track').track.cues?.length===13);
        await page.locator('#follow').click();
        await page.locator('button[data-start="16"]').click();
        await page.waitForFunction(()=>document.querySelector('video').currentTime>16.05);
        await film.evaluate(v=>v.pause());
        await page.waitForFunction(()=>document.getElementById('current-line').textContent.includes('Wallet Studio'));
        assert.equal(await film.evaluate(v=>v.querySelector('track').track.cues?.length),13);
        await page.locator('#follow').click();
        assert(await page.locator('#current-line').isHidden());
        await page.locator('nav a[href$="#demo"]').click();
        await page.waitForURL(home+'#demo');
        assert(await page.locator('#draftText').isVisible());
        assert.deepEqual(problems,[]);
        console.log('PASS',engine,'offline file launch, local guide, video, 13 captions, chapter seek and return to demo');
    } finally { await browser.close(); }
}
check().catch(err=>{ console.error(err.message); process.exitCode=1; });
