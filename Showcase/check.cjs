// Developer QA for the generated self-contained page. No live accounts or app files.
const { chromium, webkit } = require('playwright');
const { pathToFileURL } = require('node:url');
const { join,resolve } = require('node:path');
const { mkdirSync,readFileSync } = require('node:fs');
const assert = require('node:assert/strict');
const [html='dist/index.html',engine='webkit',out='browser-checks',quick]=process.argv.slice(2);
const localFile = pathToFileURL(resolve(html)).href;
const axe = readFileSync(require.resolve('axe-core/axe.min.js'),'utf8');
mkdirSync(out,{recursive:true});
async function run(){
    let browser;
    const launch = ()=>engine==='webkit' ? webkit.launch({headless:true}) :
        chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking']});
    const failures=[];
    // Browser processes can stall while a simulator is using most available memory.
    // Keep the failed viewport identifiable and leave no orphaned QA session.
    let watchdog;
    const arm = label=>{
        clearTimeout(watchdog);
        watchdog=setTimeout(()=>{
            console.error("Browser check timed out at "+label);
            process.exitCode=1;
            void browser?.close();
        },120000);
        watchdog.unref();
    };
    arm("startup");
    try {
        let context, page;
        // Keep a single page alive. Repeated large screenshots and axe checks
        // must not retain old documents across viewport changes.
        const openViewport = async viewport=>{
            if (browser) await browser.close();
            browser=await launch();
            context = await browser.newContext({viewport,offline:true,reducedMotion:'reduce',locale:'en-GB',deviceScaleFactor:1});
            page=await context.newPage();
            page.setDefaultTimeout(15000);
            page.on('pageerror',e=>failures.push('JS '+e.message));
            page.on('console',m=>{
                if(m.type()==='error' && !m.text().includes('favicon')) failures.push('Console '+m.text().slice(0,165));
            });
            page.on('request',r=>{if(!/^(file:|data:|about:)/.test(r.url())) failures.push('Off-page request '+r.url().slice(0,120));});
        };
        const find=s=>page.locator(s);
        const act=key=>find('[data-act="'+key+'"]').click();
        const shot=async name=>page.screenshot({path:join(out,name+'.png'),caret:'initial',fullPage:false});
        const focus=async selector=>find(selector).evaluate(el=>el.scrollIntoView({block:'start',behavior:'instant'}));
        const focusVisible=async selector=>{
            const info=await find(selector).evaluate(el=>{
                const rect=el.getBoundingClientRect();
                return {focused:el===document.activeElement,top:rect.top,bottom:rect.bottom,height:innerHeight};
            });
            assert(info.focused && info.top>=-1 && info.bottom<=info.height+1,selector+' should have visible focus '+JSON.stringify(info));
        };
        const geometry=async label=>{
            const problem=await page.evaluate(()=>{
                const width=document.documentElement.clientWidth;
                const edges=Array.from(document.querySelectorAll('main button,main input,main select,main textarea,main .workbench,main img,nav a'))
                    .filter(el=>el.getClientRects().length&&el.getBoundingClientRect().width>1)
                    .filter(el=>el.getBoundingClientRect().right>width+1 || el.getBoundingClientRect().left< -1)
                    .map(el=>el.id||el.innerText||el.tagName);
                return [width,document.documentElement.scrollWidth,edges];
            });
            if(problem[0]<problem[1]-1||problem[2].length) failures.push(label+' overflow '+JSON.stringify(problem).slice(0,195));
        };
        const checks=async label=>{
            await page.evaluate(axe);
            const findings=await page.evaluate(async()=>{
                const r=await window.axe.run(document,{runOnly:{type:'tag',values:['wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']},resultTypes:['violations']});
                return r.violations.map(v=>v.id+' '+v.nodes.slice(0,4).map(n=>n.target.join(' ')+':'+n.failureSummary.slice(0,140)).join(' '));
            });
            if(findings.length) failures.push(...findings.map(f=>label+' '+f));
        };
        const sizes=quick ? [[1440,950],[390,844]]:[[320,568],[390,844],[375,667],[430,932],[700,880],[768,1024],[820,1180],[1024,768],[1440,950]];
        for (const [width,height] of sizes){
            arm(engine+' '+width+' × '+height);
            console.log('Testing', engine, width, height);
            await openViewport({width,height});
            await page.goto(localFile,{waitUntil:'load'});
            await page.evaluate(()=>window.scrollTo(0,0));
            if (!await find('#draftText').count()) throw Error('No draft field. '+failures.join(' ').slice(0,280));
            // Playwright inserts a transient style during WebKit screenshots. Keep the CSP intact.
            const snap=engine!=='webkit' && [1440,820,390,320].includes(width);
            if(snap) await shot('Home'+width);
            if(width<=380) assert((await find('h1').boundingBox()).height < 119,'The headline should use two lines on small phones');
            await geometry(width+' draft');
            assert.equal(await find('.hero-copy').evaluate(el=>getComputedStyle(el).animationName),'none');
            assert(await find('[data-project="0"] small').isVisible(),'Draft state is missing at '+width);
            await find('.hero a[href="#demo"]').click();
            await page.waitForFunction(()=>document.querySelector('#demo').getBoundingClientRect().top<24);
            if(width<=700 && height<=720) {
                assert.equal(await find('.mode-short:visible').count(),4);
                await find('#phone-demo').getByText('Mobile',{exact:true}).waitFor({state:'visible'});
                assert.equal(await page.getByRole('button',{name:/Mobile.*Phone.*iPad/}).count(),1);
                const buttons=await find('[data-screen]').evaluateAll(nodes=>nodes.map(node=>{
                    const rect=node.getBoundingClientRect();
                    return [rect.top,rect.width,rect.height];
                }));
                assert(buttons.every(([top,w,h])=>Math.abs(top-buttons[0][0])<1 && w>=44 && h>=44));
            }
            const first=await find('[data-act="preview"]').boundingBox();
            assert(first.y>=0 && first.y+first.height<=height,'First action below the fold at '+width);
            assert.equal(await find('#inboxSummary').textContent(),'3 open · 1 for you');
            if(snap) await shot('Draft'+width);
            const keyboardCheck=width===320 || width===390;
            if(keyboardCheck){
                await find('#draftText').fill('Long example for testing. '.repeat(40).slice(0,1000));
                await find('[data-act="preview"]').press('Enter');
                await focusVisible('#full');
                await focus('[data-act="edit"]');
                await find('[data-act="edit"]').press('Enter');
                await focusVisible('#draftText');
                assert.equal((await find('#draftText').inputValue()).length,1000);
                await find('#reset').click();
            }
            assert.match(await find('#total').innerText(),/220 projects/);
            if (!quick && [390,1440].includes(width)) await checks('draft'+width);
            if(keyboardCheck || width===1440){
                // Follow the optional path across all three examples. Reading a
                // different project in the inbox must not displace the Mac draft.
                const initial=await find('#draftText').inputValue();
                await act('example');assert.notEqual(await find('#draftText').inputValue(),initial);
                await act('example');assert.equal(await find('#draftText').inputValue(),initial);
                await find('[data-project="1"]').click();
                await find('[data-task="3"]').click();
                await find('#draftText').fill('Keep this Atlas draft.');
                await act('preview');await find('[data-act="to-team"]').press('Enter');
                await focusVisible('[data-screen="team"]');
                assert.match(await find('.project-head').textContent(),/Wallet/);
                await find('[data-project="2"]').click();
                await act('assign');await act('commit');
                assert.equal(await find('#inboxSummary').textContent(),'3 open · 2 for you');
                assert.equal(await find('.mine').count(),2);
                await find('#account').selectOption('study');
                assert.equal(await find('#inboxSummary').textContent(),'3 open · 1 for you');
                await find('#account').selectOption('personal');
                assert.equal(await find('#inboxSummary').textContent(),'3 open · 2 for you');
                await find('[data-project="0"]').click();await find('[data-choice="0"]').click();
                await act('reply');await act('commit');await act('advance');
                assert.match(await find('.project-head').textContent(),/Beacon/,'Show your open requests first');
                await find('[data-choice="1"]').click();await act('reply');await act('commit');
                await find('[data-act="to-local"]').press('Enter');
                await focusVisible('[data-screen="local"]');
                await find('#consent').check();await act('simulate');
                await find('[data-act="to-draft"]').press('Enter');
                await focusVisible('[data-screen="draft"]');
                assert.equal(await find('#draftText').inputValue(),'Keep this Atlas draft.');
                assert.equal(await find('[data-task="3"]').getAttribute('aria-pressed'),'true');
                await find('[data-screen="team"]').click();
                assert.match(await find('.project-head').textContent(),/Beacon/);
                assert.equal(await find('#inboxSummary').textContent(),'1 open · 0 for you');
                await find('#reset').click();
                assert.equal(await find('#draftText').inputValue(),initial);
                assert.equal(await find('#inboxSummary').textContent(),'3 open · 1 for you');
            }
            await find('[data-project="1"]').click();
            await find('#draftText').fill('<b>My test note</b>');
            await act('example');
            assert.match(await find('#draftText').inputValue(),/recent designs/);
            await find('#draftText').fill('My separate example edit');
            await act('example');
            assert.equal(await find('#draftText').inputValue(),'<b>My test note</b>');
            await find('[data-task="2"]').click();
            await act('preview');
            assert.match(await find('#preview').textContent(),/<b>My test note<\/b>[\s\S]*approval/);
            assert.equal(await find('#preview b').count(),0);
            await find('#account').selectOption('study');
            assert.equal(await find('#draftText').inputValue(),'');
            await find('#account').selectOption('personal');
            assert.equal(await find('#draftText').inputValue(),'<b>My test note</b>');
            await find('[data-screen="team"]').click();
            await find('[data-project="0"]').click();
            await find('[data-choice="2"]').click();
            await focus('.workbench');
            if(snap)await shot('Team'+width);
            await geometry(width+' team');
            if(!quick && width===390) await checks('team');
            assert(await find('[data-project="1"] small').isVisible(),'Owner is missing at '+width);
            if(keyboardCheck){
                for(const origin of ['assign','reply']){
                    await find('[data-act="'+origin+'"]').press('Enter');
                    await focusVisible('#review');
                    await find('[data-act="back"]').press('Enter');
                    await focusVisible('[data-act="'+origin+'"]');
                }
            }
            await act('assign');
            await act('commit');
            assert.match(await find('.owner').innerText(),/Sam/);
            await act('assign');
            assert.match(await find('.owner').innerText(),/you/);
            await act('reply');
            await find('#account').selectOption('study');
            assert.equal(await find('[data-act="commit"]').count(),0);
            assert(await find('[data-act="reply"]').isDisabled());
            await find('#account').selectOption('personal');
            await act('reply');await act('commit');
            assert.match(await find('.outgoing').textContent(),/both side/);
            await act('undo');await act('reply');await act('commit');await act('advance');
            assert.match(await find('.project-head').textContent(),/Atlas/);
            if(keyboardCheck || width===1440){
                for(let i=1;i<3;i++){
                    await find('[data-choice="0"]').click();
                    await act('reply');await act('commit');
                    if(i===1) await act('advance');
                }
                assert.match(await find('#saved').textContent(),/All example requests answered/);
                assert.equal(await find('#inboxSummary').textContent(),'All answered');
                assert.equal(await find('[data-act="advance"]').count(),0);
                assert.equal(await find('.projects small').allTextContents().then(labels=>labels.filter(n=>n==='Replied').length),3);
                await act('undo');
                assert.match(await find('.project-head').textContent(),/Beacon/);
                assert(await find('[data-act="reply"]').isEnabled());
                await find('[data-project="0"]').click();await act('advance');
                assert.match(await find('.project-head').textContent(),/Beacon/);
            }
            if(keyboardCheck || width===1440){
                await act('compose');
                const custom = '<b>My reply</b>\n'+'x'.repeat(470);
                assert(await find('[data-act="reply"]').isDisabled());
                await find('#customReply').fill(custom);
                await act('compose');
                assert(await find('[data-act="reply"]').isEnabled());
                await act('compose');
                assert.equal(await find('#customReply').inputValue(),custom);
                await act('reply');
                assert.equal(await find('#reviewBody').textContent(),custom);
                assert.equal(await find('#reviewBody b').count(),0);
                await geometry(width+' custom review');
                await find('#account').selectOption('study');
                assert.equal(await find('#reviewBody').count(),0);
                await act('compose');
                assert.equal(await find('#customReply').inputValue(),'');
                await find('#account').selectOption('personal');
                assert.equal(await find('#customReply').inputValue(),custom);
                await act('reply');
                await act('commit');
                assert.equal(await find('.outgoing').textContent(),custom);
                await geometry(width+' custom answer');
                await act('undo');
                assert.equal(await find('#customReply').inputValue(),custom);
                if(width===390){
                    await find('#customReply').fill('Show the available amount first and keep the total below it.');
                    if(snap) await shot('Compose'+width);
                    if(!quick) await checks('custom reply');
                }
            }
            await find('#account').selectOption('personal');
            await find('[data-screen="mobile"]').click();
            const pick = n => find('[data-pick="'+n+'"]');
            const phone = n => find('[data-mobile="'+n+'"]');
            assert(await find('[data-act="names"]').isDisabled());
            await pick(0).click();
            await pick(2).click();
            await act('names');
            assert.match(await find('#namesOnly').innerText(),/Wallet Studio[\s\S]*Beacon API/);
            assert.doesNotMatch(await find('#namesOnly').innerText(),/Atlas Studio|account|fit on a small screen/);
            await geometry(width+' name review');
            if(snap) await shot('Names'+width);
            const sample=find('#sampleTransfer');
            await act('sample-qr');
            assert(await sample.isVisible());
            assert.equal(await find('#sampleLabels').textContent(),'Wallet Studio · Beacon API');
            const assertCode=async mask=>{
                const picture=find('#sampleImage');
                await picture.evaluate(node=>node.decode());
                const expected=readFileSync(join(__dirname,'media','sample-'+mask+'.png')).toString('base64');
                assert.equal(await picture.getAttribute('src'),'data:image/png;base64,'+expected);
                if(width===1440 && snap){
                    const folder=join(out,'codes');
                    mkdirSync(folder,{recursive:true});
                    await picture.screenshot({path:join(folder,'sample-'+mask+'.png')});
                }
                const r=await picture.boundingBox();
                assert(r.width>=160 && Math.abs(r.width-r.height)<1 && r.x>=0 && r.x+r.width<=width+1,'Sample image should be square and fit the screen');
                assert(await sample.evaluate(node=>node.scrollWidth<=node.clientWidth+1));
            };
            await assertCode(5);
            await focusVisible('#closeCode');
            if(snap) await shot('SampleCode'+width);
            if(!quick && [390,1440].includes(width)) await checks('sample code '+width);
            await page.keyboard.press('Escape');
            assert(!await sample.isVisible());
            assert.equal(await find('#sampleImage').getAttribute('src'),null);
            assert.equal(await find('#sampleLabels').textContent(),'');
            assert(await find('[data-act="sample-qr"]').evaluate(node=>node===document.activeElement));
            assert.equal(await find('[data-mobile]').count(),0);
            if(width===1440){
                for(const mask of [1,2,3,4,6,7,5]){
                    for(let n=0;n<3;n++){
                        if((await pick(n).getAttribute('aria-pressed')==='true')!==Boolean(mask&(1<<n))) await pick(n).click();
                    }
                    await act('names');
                    await act('sample-qr');
                    await assertCode(mask);
                    const names=['Wallet Studio','Atlas Studio','Beacon API'].filter((_,n)=>mask&(1<<n));
                    assert.equal(await find('#sampleLabels').textContent(),names.join(' · '));
                    await find('#closeCode').click();
                    assert(!await sample.isVisible());
                    assert(await find('[data-act="sample-qr"]').evaluate(node=>node===document.activeElement));
                }
            }
            await find('#account').selectOption('study');
            assert.equal(await find('#namesOnly').count(),0);
            assert(await find('[data-act="names"]').isDisabled());
            await find('#account').selectOption('personal');
            assert.equal(await find('[data-act="add-names"]').count(),0);
            await act('names');
            await pick(2).click();
            assert.equal(await find('[data-act="add-names"]').count(),0);
            await pick(2).click();
            await act('names');
            await act('add-names');
            assert.equal(await find('[data-mobile]').count(),2);
            await phone(2).click();
            assert.equal(await find('#mobileText').inputValue(),'');
            assert(await find('[data-act="ready"]').isDisabled());
            const note='Explain the offline flow. <b>Example</b>';
            await find('#mobileText').fill(note);
            await phone(0).click();
            assert.equal(await find('#mobileText').inputValue(),'');
            await phone(2).click();
            assert.equal(await find('#mobileText').inputValue(),note);
            await act('ready');
            const prepared=await find('#phonePreview').textContent();
            assert(prepared.startsWith(note));
            assert.doesNotMatch(prepared,/Beacon API|Personal|Wallet Studio/);
            assert.equal(await find('#phonePreview b').count(),0);
            await geometry(width+' mobile result');
            if(!quick && [390,1440].includes(width)) await checks('mobile preview '+width);
            await find('#account').selectOption('study');
            assert.equal(await find('[data-mobile]').count(),0);
            assert.equal(await find('#phonePreview').count(),0);
            await find('#account').selectOption('personal');
            assert.equal(await find('#phonePreview').count(),0);
            await phone(2).click();
            assert.equal(await find('#mobileText').inputValue(),note);
            if(snap) await shot('PhoneDemo'+width);
            await act('restart-preview');
            const setting = find('#demoSwitch');
            assert.equal(await setting.getAttribute('aria-checked'),'false');
            assert.equal(await find('#afterLaunch').textContent(),'No saved project names');
            await setting.press('Space');
            assert.equal(await setting.getAttribute('aria-checked'),'true');
            assert.match(await find('#afterLaunch').textContent(),/Wallet Studio.*Beacon API/);
            assert.doesNotMatch(await find('#pocket').innerText(),/offline flow|Atlas Studio/);
            assert.match(await find('.no-drafts').textContent(),/always clears/);
            await geometry(width+' name retention preview');
            if(snap) await shot('Remember'+width);
            if(!quick && [390,1440].includes(width)) await checks('remember names '+width);
            await setting.press('Enter');
            assert.equal(await setting.getAttribute('aria-checked'),'false');
            await act('back-to-phone');
            assert.equal(await find('#mobileText').inputValue(),note);
            await act('restart-preview');
            await setting.click();
            await find('#account').selectOption('study');
            assert.equal(await setting.count(),0);
            assert.equal(await find('[data-mobile]').count(),0);
            await find('#account').selectOption('personal');
            assert.equal(await find('#mobileText').inputValue(),note);
            await act('restart-preview');
            assert.equal(await setting.getAttribute('aria-checked'),'false');
            await act('back-to-phone');
            await find('[data-screen="local"]').click();
            for (const [ram,expected] of [[8,'0.6B'],[16,'1.7B'],[64,'14B'],[512,'235B']]){
                await find('#ram').selectOption(String(ram));
                assert((await find('.model-result').innerText()).includes(expected));
            }
            await find('#chip').selectOption('intel');
            assert.equal(await find('.model-result strong').first().textContent(),'Qwen3 4B');
            await act('decline');assert.equal(await find('#held').count(),1);
            await act('again');await find('#pressure').check();
            assert.equal(await find('#consent').count(),0);
            await find('#pressure').uncheck();
            assert(await find('[data-act="simulate"]').isDisabled());
            await find('#consent').check();await find('#account').selectOption('study');
            assert(await find('[data-act="simulate"]').isDisabled(),'Consent stays with one task and account');
            await find('#account').selectOption('personal');
            assert(!await find('#consent').isChecked());
            await find('#consent').check();await act('simulate');
            assert.equal(await find('#result').count(),1);
            await focus('.workbench');
            if(snap) await shot('Local'+width);
            await geometry(width+' local');
            if(!quick && width===390)await checks('local');
            await find('#reset').click();
            await find('#next').click();assert.match(await find('#page').innerText(),/^2 of 44/);
            const firstResult='#sources article:first-child';
            await focusVisible(firstResult+' h3');
            assert.match(await find(firstResult+' h3').textContent(),/^Page 2 of 44/);
            if(keyboardCheck){
                // macOS WebKit skips links on plain Tab under its default
                // keyboard settings. Option-Tab includes all page controls.
                const linkTab = engine==='webkit' && process.platform==='darwin' ? 'Alt+Tab' : 'Tab';
                await page.keyboard.press(linkTab);
                await focusVisible(firstResult+' a');
            }
            await find('#prev').click();
            await focusVisible(firstResult+' h3');
            assert.match(await find(firstResult+' h3').textContent(),/^Page 1 of 44/);
            await find('#find').fill('element-hq/element-x-ios');assert.equal(await find('#sources article').count(),1);
            await find('#find').fill('');
            await find('#status').selectOption('later');
            assert.equal(await find('#total').textContent(),'98 projects');
            await find('#theme').selectOption('Mobile workflows');
            await geometry(width+' research');
            await find('[data-device="phone"]').click();
            await focus('#tour');if(snap)await shot('Gallery'+width);
            const thumb=await find('#screenshot').boundingBox();
            const label=await find('.zoom-label').boundingBox();
            assert(label.y>=thumb.y+thumb.height,'Zoom button overlaps the screenshot');
            await find('.zoom').click();assert(await find('#enlarged').isVisible());
            if (width<=700){
                await find('#bigshot').evaluate(img=>img.decode());
                assert((await find('#bigshot').boundingBox()).height>thumb.height,'Enlarged image should be larger');
                assert(await find('#image-pane').evaluate(el=>el.scrollHeight>el.clientHeight),'Zoomed image must scroll');
                await find('#image-pane').focus();
                await focusVisible('#image-pane');
            }
            await page.keyboard.press('Escape');assert(!await find('#enlarged').isVisible());
            for (const device of ['mac','phone','pad']) {
                await find('[data-device="'+device+'"]').click();
                await find('[data-shot="0"]').click();
                await find('#screenshot').evaluate(img=>img.decode());
                const first=await find('#screenshot').getAttribute('alt');
                const second=find('[data-shot="1"]');
                await second.focus();
                await page.keyboard.press('Enter');
                await find('#screenshot').evaluate(img=>img.decode());
                assert.equal(await second.getAttribute('aria-pressed'),'true');
                assert.equal(await find('[data-shot="0"]').getAttribute('aria-pressed'),'false');
                assert.notEqual(first,await find('#screenshot').getAttribute('alt'));
                assert.equal(await find('#captions li').count(),3);
                assert((await second.boundingBox()).height >= 44);
                await geometry(width+' '+device+' second screenshot');
                if (snap) { await focus('#tour'); await shot('Gallery-'+device+'-'+width); }
                const third=find('[data-shot="2"]');
                await third.click();
                await find('#screenshot').evaluate(img=>img.decode());
                assert.equal(await third.getAttribute('aria-pressed'),'true');
                assert.match(await find('#screenshot').getAttribute('alt'),/temporary QR code|Simulator review|iPad project list/);
                assert((await third.boundingBox()).height>=44);
                await geometry(width+' '+device+' transfer example');
                if(snap){ await focus('#tour'); await shot('Transfer-'+device+'-'+width); }
                await second.click();
            }
            await find('[data-device="phone"]').click();
            assert.equal(await find('[data-shot="1"]').getAttribute('aria-pressed'),'true');
            assert.match(await find('#screenshot').getAttribute('alt'),/request editor/);
            await find('.zoom').click();
            await find('#bigshot').evaluate(img=>img.decode());
            assert.equal(await find('#bigshot').getAttribute('alt'),await find('#screenshot').getAttribute('alt'));
            await page.keyboard.press('Escape');
            await find('[data-device="pad"]').click();
            await find('#screenshot').evaluate(img=>img.decode());
            await geometry(width+' tablet');
            assert(await page.evaluate(()=>Array.from(document.querySelectorAll('img[src]')).every(n=>n.naturalWidth>0)));
            console.log('Checked',engine,width,height);
        }
        arm(engine+' standard motion');
        await page.emulateMedia({reducedMotion:'no-preference'});
        await page.reload({waitUntil:'load'});
        const motion=await page.evaluate(async()=>{
            const nodes=['.ridge','.hero-copy','.editor'].map(sel=>document.querySelector(sel));
            const names=nodes.map(el=>getComputedStyle(el).animationName);
            await Promise.all(nodes.flatMap(el=>el.getAnimations().map(animation=>animation.finished)));
            return {names,visible:nodes.every(el=>getComputedStyle(el).opacity==='1')};
        });
        assert.deepEqual(motion.names,['arrival','lift','lift']);
        assert(motion.visible,'Animated content must become visible');
        await find('[data-screen="team"]').click();
        assert(await find('[data-choice="0"]').isVisible());
        await page.goto(localFile+'#phone-demo',{waitUntil:'load'});
        await page.waitForFunction(()=>document.querySelector('#stage')?.dataset.mode==='mobile');
        assert.equal(await find('#phone-demo').getAttribute('aria-pressed'),'true');
        assert(await find('[data-act="names"]').isDisabled());
        await page.reload({waitUntil:'load'});
        assert.equal(await find('#stage').getAttribute('data-mode'),'mobile');
        await page.setViewportSize({width:844,height:390});
        await find('[data-pick="0"]').click();
        await act('names');
        await act('sample-qr');
        await find('#sampleImage').evaluate(img=>img.decode());
        await focusVisible('#closeCode');
        await geometry('landscape sample code');
        const rectangle=await find('#sampleImage').boundingBox();
        assert(rectangle.height>=160 && rectangle.y+rectangle.height<=390,'QR image should fit in landscape');
        if(engine==='chrome')await shot('SampleLandscape');
        await find('#closeCode').click();
        assert.equal(await find('[data-mobile]').count(),0);
        console.log('Checked',engine,'standard motion, phone example link, landscape sample code and keyboard navigation');
        assert(!failures.length,Array.from(new Set(failures)).join('\n').slice(0,2000));
        console.log('PASS. No remote requests, script errors, overflow or tested interaction failures.'+(quick?'':' Automated accessibility checks passed.'));
    }finally{clearTimeout(watchdog);await browser?.close();}
}
run().catch(e=>{console.error(e.message.slice(0,2400));process.exitCode=1;});
