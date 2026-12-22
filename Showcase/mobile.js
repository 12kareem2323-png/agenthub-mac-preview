// In-memory walkthrough. Only indices in the fixed sample catalogue can cross
// from the mock Mac to the mock phone. Neither side can touch a real clipboard.
function mobileWorkspace() {
    return {picked:new Set(),added:new Set(),active:null,notes:projects.map(()=>'')};
}
let mobileStep='list';
function selectedNames(state) {
    return projects.map((_,i)=>i).filter(i=>state.picked.has(i) && !state.added.has(i));
}
// Each bit selects a fixed example. These pictures are generated and decoded
// at release time, so no draft or account string can enter a barcode.
const sampleDialog=$('#sampleTransfer');
function clearSampleCode() {
    $('#sampleImage').removeAttribute('src');
    $('#sampleLabels').textContent='';
}
function closeSampleCode(restore=false) {
    if (!sampleDialog.open) return;
    sampleDialog.close();
    clearSampleCode();
    if (restore===true && !document.hidden) revealFocus($('[data-act="sample-qr"]'));
}
function showSampleCode(ids) {
    if(screen!=='mobile' || mobileStep!=='review' || !ids.length || sampleDialog.open) return;
    const mask=ids.reduce((value,id)=>value|(1<<id),0);
    const picture=SAMPLE_CODES[mask-1];
    if(!picture) return;
    $('#sampleImage').src=picture;
    $('#sampleLabels').textContent=ids.map(id=>projects[id].name).join(' · ');
    // A pointer click alone does not focus the originating button in Safari.
    $('[data-act="sample-qr"]').focus({preventScroll:true});
    sampleDialog.showModal();
    sampleDialog.scrollTop=0;
}
$('#closeCode').addEventListener('click',()=>closeSampleCode(true));
sampleDialog.addEventListener('cancel',e=>{e.preventDefault();closeSampleCode(true);});
sampleDialog.addEventListener('click',e=>{if(e.target===sampleDialog)closeSampleCode(true)});
document.addEventListener('visibilitychange',()=>{ if(document.hidden) closeSampleCode(); });
window.addEventListener('pagehide',closeSampleCode);
function mobileAction(data) {
    const state=workspace().phone;
    if(data.pick!==undefined) {
        const id=Number(data.pick);
        if(!projects[id] || state.added.has(id)) return;
        if(state.picked.has(id)) state.picked.delete(id); else state.picked.add(id);
        mobileStep='list';
        draw('[data-pick="'+id+'"]');
        return;
    }
    if(data.mobile!==undefined) {
        const id=Number(data.mobile);
        if(!state.added.has(id)) return;
        state.active=id;
        mobileStep='list';
        draw('[data-mobile="'+id+'"]');
        return;
    }
    const pending=selectedNames(state);
    switch(data.act) {
    case 'names':
        if(!pending.length) return;
        mobileStep='review';
        draw('#checkNames');
        break;
    case 'sample-qr':
        showSampleCode(pending);
        break;
    case 'cancel-names':
        mobileStep='list';
        draw('[data-act="names"]','No names added.');
        break;
    case 'add-names':
        if(mobileStep!=='review' || !pending.length) return;
        for(const id of pending) state.added.add(id);
        state.active=pending[0];
        state.picked.clear();
        mobileStep='list';
        draw('[data-mobile="'+state.active+'"]','Names added to this sample account. The new drafts are empty.');
        break;
    case 'restart-preview':
        if(!state.added.size || mobileStep!=='list') return;
        mobileStep='restart';
        draw('#restartTitle');
        break;
    case 'remember-demo':
        if(mobileStep!=='restart') return;
        showRememberOutcome(state,$('#demoSwitch').getAttribute('aria-checked')!=='true');
        break;
    case 'back-to-phone':
        mobileStep='list';
        draw('[data-act="restart-preview"]');
        break;
    case 'ready':
        if(!state.added.has(state.active) || !state.notes[state.active].trim()) return;
        mobileStep='request';
        draw('#prepared');
        break;
    case 'return-to-text':
        mobileStep='list';
        draw('#mobileText');
        break;
    case 'question':
        if(!state.added.has(state.active) || state.notes[state.active]) return;
        state.notes[state.active]=projects[state.active].draft;
        draw('#mobileText');
        break;
    case 'to-team': continueTo('team');break;
    }
}
// Preview the next launch without discarding a typed example or saving any
// settings in the browser. Only the current account's sample names are visible.
function showRememberOutcome(state,on) {
    $('#demoSwitch').setAttribute('aria-checked',String(on));
    $('#switchState').textContent=on?'On':'Off';
    const names=on ? Array.from(state.added,id=>projects[id].name) : [];
    $('#afterLaunch').textContent=on ? names.join(' · ') : 'No saved project names';
    $('#storageDetail').textContent=on ?
        'After you confirm in the app, all accounts keep their names on this device. Turning it off removes the saved list.' :
        'Saving starts off. Quit the app and your added names clear along with your drafts.';
}
function drawMobile() {
    const state=workspace().phone;
    const pending=selectedNames(state);
    const choices=projects.map((p,i)=>{
        const known=state.added.has(i);
        const checked=state.picked.has(i);
        return '<button type="button" data-pick="'+i+'" aria-pressed="'+checked+'"'+(known?' disabled':'')+'>'+
            '<span class="app-icon '+p.code+'">'+icon(p.code)+'</span>'+
            '<span>'+p.name+'<small>'+(known?'On phone':checked?'Selected':'Select name')+'</small></span></button>';
    }).join('');
    const count=pending.length;
    const ready='<button type="button" class="solid put-names" data-act="names"'+(count?'':' disabled')+'>'+
        (count ? 'Review '+count+(count===1?' name':' names') : 'Review names')+icon('forward')+'</button>';
    stage.innerHTML='<aside class="queue"><h3>On your Mac</h3><div class="projects">'+choices+'</div>'+
        (state.added.size===projects.length ? '<p class="all-added">'+icon('check')+' All names added</p>' : ready)+
        '<p class="side-hint">'+icon('lock')+'The app shares only the names you select. Your folders and Mac drafts stay put.</p></aside>'+
        '<div class="editor" id="pocket"></div>';
    const area=$('#pocket');
    if(mobileStep==='review') {
        area.innerHTML='<div class="paper"><h3 tabindex="-1" id="checkNames">Check the names</h3>'+
            '<p>On your phone, tap Add projects, then Scan from Mac. This demo shows what you would see after scanning.</p>'+
            '<ul id="namesOnly">'+pending.map(i=>'<li>'+icon('folder')+projects[i].name+'</li>').join('')+'</ul>'+
            '<p class="hint">New drafts start empty in '+displayName()+'.</p></div>'+
            '<div class="action-line"><button class="solid" data-act="add-names">'+icon('check')+' Add to demo</button>'+
            '<button class="plain" data-act="cancel-names">Cancel</button></div>'+
            '<button class="sample-qr" data-act="sample-qr" aria-haspopup="dialog" aria-controls="sampleTransfer">'+
            icon('phone')+' Show QR code for the app</button>';
    } else if(!state.added.size) {
        area.innerHTML='<div class="pocket-banner" aria-hidden="true"></div>'+
            '<h3>Bring project names to your phone.</h3>'+
            '<p>Choose one or more sample projects, then select <strong>Review names</strong>. Try writing one request per project.</p>'+
            '<p class="hint">'+icon('phone')+' The demo uses no camera. In the app you can scan a code or type a list.</p>';
    } else {
        const current=state.active;
        const buttons=Array.from(state.added,id=>'<button type="button" data-mobile="'+id+'" aria-pressed="'+
            (current===id)+'">'+icon('folder')+projects[id].name+'<small>'+(state.notes[id].trim()?'Draft':'Empty')+'</small></button>');
        const menu='<h3>On your phone</h3><div class="pocket-projects" role="group" aria-label="Projects on this phone">'+buttons.join('')+'</div>';
        if(mobileStep==='restart') {
            area.innerHTML='<h3 id="restartTitle" tabindex="-1">What comes back after quitting?</h3>'+
                '<p>Try the setting here. The demo keeps your example open and saves nothing on your device.</p>'+
                '<button type="button" role="switch" id="demoSwitch" data-act="remember-demo" aria-checked="false" aria-labelledby="switchTitle">'+
                '<span id="switchTitle">Remember names on this device</span>'+
                '<span aria-hidden="true" id="switchState">Off</span><span class="knob" aria-hidden="true"></span></button>'+
                '<div class="return-card" role="status" aria-atomic="true">'+
                '<h4>After unlock · '+displayName()+'</h4><p id="afterLaunch"></p>'+
                '<p class="no-drafts">'+icon('lock')+' Draft text always clears</p></div>'+
                '<p class="hint" id="storageDetail"></p>'+
                '<button type="button" class="plain" data-act="back-to-phone">'+icon('back')+'Back to your request</button>';
            showRememberOutcome(state,false);
            return;
        }
        if(mobileStep==='request') {
            area.innerHTML=menu+'<div class="paper"><h4 id="prepared" tabindex="-1">Review request</h4>'+
                '<p id="phonePreview"></p><p class="hint">Only your request and the instructions above would be copied.</p></div>'+
                '<div class="action-line"><button class="solid" data-act="return-to-text">'+icon('edit')+' Keep editing</button>'+
                '<button class="plain" data-act="to-team">Try the inbox '+icon('forward')+'</button></div>';
            $('#phonePreview').textContent=state.notes[current].trim()+'\n\n'+REQUEST_TEMPLATES[0];
            return;
        }
        area.innerHTML=menu+'<div class="draft"><div class="label"><label for="mobileText">'+icon('edit')+'Ask a question</label></div>'+
            '<textarea id="mobileText" maxlength="1000" rows="3" autocomplete="off" spellcheck="false" placeholder="Type a sample question…" aria-describedby="phoneNote"></textarea>'+
            '<div class="action-line"><button class="solid" data-act="ready">Review request '+icon('forward')+'</button>'+
            '<button class="plain" data-act="question">'+icon('light')+' Use example</button></div></div>'+
            '<p class="hint" id="phoneNote">'+icon('lock')+' No account label or project name is added to your request.</p>'+
            '<button class="plain" type="button" data-act="restart-preview">What if I quit? '+icon('forward')+'</button>';
        const field=$('#mobileText');
        field.value=state.notes[current];
        const update=()=>{
            state.notes[current]=field.value;
            const filled=!!field.value.trim();
            $('[data-act="ready"]').disabled=!filled;
            $('[data-act="question"]').hidden=!!field.value;
            $('[data-mobile="'+current+'"] small').textContent=filled?'Draft':'Empty';
        };
        update();
        field.addEventListener('input',update);
    }
}
