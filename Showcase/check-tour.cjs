// Serve only the public tour assets on an ephemeral loopback port during QA.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {join} = require('node:path');
const {createServer} = require('node:http');
const {chromium, webkit} = require('playwright');
const engine = process.argv[2] || 'chrome';
const output = process.argv[3] || 'browser-checks';
const mime = {
    'tour/index.html':'text/html; charset=utf-8', 'tour/tour.css':'text/css',
    'tour/tour.js':'application/javascript', 'media/agenthub.svg':'image/svg+xml',
    'tour/Cover.jpg':'image/jpeg', 'tour/Walkthrough.mp4':'video/mp4',
    'tour/Walkthrough.vtt':'text/vtt; charset=utf-8', 'tour/GettingStarted.pdf':'application/pdf'
};
const root = '/agenthub-mac-preview/Showcase/';
const server = createServer((req,res)=>{
    const name = req.url===root+'tour/' ? 'tour/index.html' : req.url.slice(root.length);
    if (!req.url.startsWith(root) || !Object.hasOwn(mime,name)) return res.writeHead(404).end();
    const path = join(__dirname,name);
    const size = fs.statSync(path).size;
    const range = /^bytes=(\d+)-(\d*)$/.exec(req.headers.range || '');
    const start = range ? Number(range[1]) : 0;
    const end = range?.[2] ? Math.min(size-1,Number(range[2])) : size-1;
    if(start>end) return res.writeHead(416).end();
    const headers = {'Content-Length':end-start+1,'Accept-Ranges':'bytes','Content-Type':mime[name]};
    if (range) headers['Content-Range']='bytes '+start+'-'+end+'/'+size;
    res.writeHead(range ? 206 : 200,headers);
    if (req.method === 'HEAD') return res.end();
    const file = fs.createReadStream(path,{start,end});
    res.on('close',()=>file.destroy());
    file.pipe(res);
});
async function check() {
    fs.mkdirSync(output,{recursive:true});
    const browser = engine==='webkit' ? await webkit.launch() : await chromium.launch({channel:'chrome'});
    try {
        await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
        const base = 'http://127.0.0.1:'+server.address().port;
        const page = await browser.newPage({locale:'en-GB',reducedMotion:'reduce'});
        const problems=[];
        page.on('pageerror',e=>problems.push(e.message));
        // WebKit may expose same-origin blob URLs for native media controls.
        page.on('request',r=>{
            if (new URL(r.url()).origin!==base) problems.push('Unexpected origin '+new URL(r.url()).origin);
        });
        page.setDefaultTimeout(12000);
        await page.goto(base+root+'tour/',{waitUntil:'domcontentloaded'});
        const video = page.locator('video');
        await page.waitForFunction(()=>document.querySelector('video').duration===60);
        assert(await video.evaluate(v=>v.paused && v.controls && v.playsInline));
        await video.evaluate(v=>{v.muted = true; v.querySelector('track').track.mode='showing';});
        await page.waitForFunction(()=>document.querySelector('track').track.cues?.length===15);
        const follow=page.locator('#follow');
        await follow.press('Enter');
        await page.waitForFunction(()=>document.querySelector('#current-line').textContent.includes('AgentHub'));
        const buttons = page.locator('button[data-start]');
        assert.equal(await buttons.count(),7);
        for(const [width,height] of [[1440,950],[820,1180],[390,844],[320,568]]) {
            await page.setViewportSize({width,height});
            await page.screenshot({path:join(output,'Tour'+width+'.png'),fullPage:true});
            assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth &&
                Array.from(document.querySelectorAll('button,nav a,.links a,summary')).every(el=>
                    el.getBoundingClientRect().height>=44 && el.getBoundingClientRect().right<=innerWidth+1)));
            await page.evaluate(fs.readFileSync(require.resolve('axe-core/axe.min.js'),'utf8'));
            const failed = await page.evaluate(async()=>(await window.axe.run(document,{runOnly:{
                type:'tag',values:['wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']
            }})).violations.map(v=>[v.id,v.nodes[0].failureSummary]));
            assert.deepEqual(failed,[]);
            console.log('PASS',engine,width,'layout, touch targets and automated accessibility');
        }
        for(const start of [0,8,16,28,36,44,52,16]) {
            const button=page.locator('button[data-start="'+start+'"]');
            await button.focus();
            await button.press('Enter');
            await page.waitForFunction(s=>{
                const v=document.querySelector('video');
                return !v.paused && v.currentTime>s+0.05 && v.currentTime<s+2 &&
                    document.querySelector('button[aria-current="time"]')?.dataset.start===String(s);
            },start);
            await video.evaluate(v=>v.pause());
            await page.waitForFunction(s=>{
                const cue=document.querySelector('track').track.cues?.[s/4];
                return cue && document.querySelector('#current-line').textContent===cue.text.replaceAll('\n',' ');
            },start);
        }
        await video.evaluate(async v=>{v.currentTime=56.15; await v.play();});
        await page.waitForFunction(()=>{
            const v=document.querySelector('video');
            const last=document.querySelector('track').track.cues?.[14];
            return !v.paused && v.currentTime>56.3 && v.currentTime<60 &&
                last && document.querySelector('#current-line').textContent===last.text.replaceAll('\\n',' ');
        });
        await page.waitForFunction(()=>document.querySelector('video').ended);
        console.log('PASS',engine,'last cue and playback to the end');
        await follow.click();
        assert(await page.locator('#current-line').isHidden());
        await page.locator('summary').click();
        assert(await page.locator('details p').first().isVisible());
        assert.equal((await page.locator('.guide').getAttribute('href')),'GettingStarted.pdf');
        assert.deepEqual(problems,[]);
        console.log('PASS',engine,'60s, 15 timed captions, keyboard play, seven chapters, backwards seek, transcript');
        await page.addInitScript(()=>{HTMLMediaElement.prototype.canPlayType=()=>'';});
        await page.reload({waitUntil:'domcontentloaded'});
        assert(await page.locator('#chapter-menu').isHidden());
        assert(await follow.isHidden());
        assert(await page.locator('#notice').innerText().then(s=>s.includes('unavailable')));
        assert(await page.locator('summary').isVisible());
        console.log('PASS',engine,'unsupported video fallback');
    } finally {
        server.close();
        await browser.close();
    }
}
check().catch(error=>{console.error(error);process.exitCode=1;});
