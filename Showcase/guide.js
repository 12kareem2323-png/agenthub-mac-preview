const gallery = {
    mac:{name:'Mac',screens:[
        {label:'Workspace',art:$('#screenshot').src,title:'Pick up where you left off.',alt:'Mac workspace with Wallet Studio, a selected account and an unsent draft.',
        steps:['Find a project by its name, cloud provider or visible account label.','Switch between personal and study drafts for the same project.','Use Command–J to jump back to the project you were editing.'],
        hint:'The Mac workspace is shown with example data. Your folders stay where they are.'},
        {label:'Add folders',art:MORE_SHOTS.mac,title:'Set up several projects at once.',alt:'Review folders window with four selected shortcuts and two different Wallet projects.',
        steps:['Select folders in Finder and press Option–Command–C to copy their paths.','In AgentHub press Shift–Command–N, paste the paths and review each name.','Check the shortcuts you want. Save them as a group or undo the whole change.'],
        hint:'Only the shortcut list changes. AgentHub does not open, move or scan these folders.'},
        {label:'Show code',art:NAME_SHOTS.mac,title:'Take just the project names.',alt:'AgentHub on Mac sharing the names Wallet Studio and Beacon API with a temporary QR code.',
        steps:['Choose File → Project names for iPhone or iPad.','Select names and review the list. Show the QR code only when your other device is ready.','Open Add projects in AgentHub on your device, then tap Scan from Mac.'],
        hint:'Anyone who sees the code can read the sample names. No paths, drafts or pairing credentials are included.'}
    ]},
    phone:{name:'iPhone',screens:[
        {label:'Team inbox',art:PHONE_SHOT,title:'Answer with one hand.',alt:'iPhone practice question with three quick replies and a review button under the editor.',
        steps:['Tap Practice, then My queue to see example requests assigned to you.','Pick a quick reply or type your own. The review button stays above the keyboard.','Review a sample reply, undo it or move to the next question.'],
        hint:'The team messages and assignments are practice data. Nothing goes to a teammate.'},
        {label:'Compose',art:MORE_SHOTS.phone,title:'Write a request on your phone.',alt:'iPhone request editor with Change selected and a draft about the available balance.',
        steps:['Choose Compose. Ask a question, request ideas, propose a change or ask for a review.','Read the complete message and choose Copy request. Only the displayed text is copied.','Check the account and project in ChatGPT, then paste on the same device within two minutes.'],
        hint:'The iOS app can copy a real request. You choose when to send it. This website never accesses your clipboard.'},
        {label:'Scan names',art:NAME_SHOTS.phone,title:'Check each name before adding it.',alt:'Simulator review of a sample list with Wallet Studio and Beacon API in the Personal account.',
        steps:['Start on Your projects. Choose your account label and tap Add projects.','Type or paste names, or tap Scan from Mac to use the camera.','Edit the list, check the account and choose Add. Tap any project to start a request.'],
        hint:'The screenshot uses a simulated code. The website never uses a camera. AgentHub project codes cannot pair a phone.'}
    ]},
    pad:{name:'iPad',screens:[
        {label:'Split view',art:PAD_SHOT,title:'Keep the queue in view.',alt:'iPad practice inbox beside the selected Wallet Studio question.',
        steps:['Filter by owner, project, agent or urgency.','Read the selected question beside the list. Filters keep the two panes together.','Review a handoff. You can undo it without losing a typed reply.'],
        hint:'This example runs on the iPad simulator. A practice handoff gives nobody access to your Mac.'},
        {label:'Focus',art:MORE_SHOTS.pad,title:'Give one draft more room.',alt:'The same iPad conversation expanded into a single editing pane.',
        steps:['Select a request and use the expand button.','Type, review and decide whether to save the answer.','Use the split view button to return to the same inbox and filters.'],
        hint:'Both layouts use the same draft. Closing the app clears temporary work.'},
        {label:'Projects',art:NAME_SHOTS.pad,title:'Find a project without reopening a draft.',alt:'iPad project list with four personal projects and a draft in Beacon.',
        steps:['Choose the account at the top. Only its projects are shown.','Look for a name or a draft marker. Search uses visible names and skips request text.','Open Accounts to remember names on this device if you choose.'],
        hint:'Saving names starts off. When enabled, the saved list leaves out draft text, folder paths and sign-in details.'}
    ]}
};
const position={mac:0,phone:0,pad:0};
function chooseDevice(device) {
    const entry=gallery[device];
    const shot=entry.screens[position[device]];
    mark('[data-device]','device',device);
    mark('[data-shot]','shot',String(position[device]));
    $('#gallery').dataset.device=device;
    for(const b of all('[data-shot]')) b.textContent=entry.screens[Number(b.dataset.shot)].label;
    $('#screenshot').src=shot.art;
    $('#screenshot').alt=shot.alt;
    $('.zoom').setAttribute('aria-label','Enlarge '+entry.name+' '+shot.label+' screenshot');
    $('#captions').innerHTML='<p class="eyebrow">'+entry.name+' · '+(device==='mac'?'Mac preview':'Simulator')+'</p><h3>'+shot.title+'</h3>'+
        '<ol>'+shot.steps.map(s=>'<li>'+s+'</li>').join('')+'</ol><p class="hint">'+shot.hint+'</p>';
}
for (const btn of all('[data-device]')) btn.addEventListener('click',()=>chooseDevice(btn.dataset.device));
for (const btn of all('[data-shot]')) btn.addEventListener('click',()=>{
    const device=$('#gallery').dataset.device;
    position[device]=Number(btn.dataset.shot);
    chooseDevice(device);
});
$('.zoom').addEventListener('click',()=>{
    const device=$('#gallery').dataset.device;
    const selected=gallery[device].screens[position[device]];
    $('#bigshot').src=selected.art;
    $('#bigshot').alt=selected.alt;
    $('#enlarged').showModal();
    $('#image-pane').scrollTo(0,0);
});
$('#enlarged').addEventListener('click',e=>{
    if(e.target===$('#enlarged')) $('#enlarged').close();
});
const names=[...new Set(NOTES.map(n=>n.theme))].sort();
for (const name of names) $('#theme').add(new Option(name,name));
let page=0;
const rows=5;
function showResearch() {
    const theme=$('#theme').value;
    const type=$('#status').value;
    const query=$('#find').value.trim().toLowerCase().split(/\s+/);
    const filtered = NOTES.filter(n=>{
        const haystack=[n.repository,n.proposal,n.theme,n.symbol,n.status].join(' ').toLowerCase();
        return (!theme||theme===n.theme) && (!type || (n.status==='Design input'?'included':'later')===type)
            && query.every(term=>haystack.includes(term));
    });
    const count=filtered.length;
    const pages=Math.ceil(count/rows);
    page=Math.max(0,Math.min(page,pages-1));
    $('#total').textContent=count+' '+(count===1?'project':'projects');
    $('#page').textContent=pages?(page+1)+' of '+pages:'';
    $('#prev').disabled=page===0;
    $('#next').disabled=page+1>=pages;
    const list=$('#sources');
    list.replaceChildren();
    if(!count){
        const clear=document.createElement('button');
        clear.className='plain';clear.textContent='No matching projects. Clear the filters.';
        clear.onclick=()=>{for (const id of ['#find','#theme','#status']) $(id).value='';page=0;showResearch();$('#find').focus();};
        list.append(clear);
    }
    for(const note of filtered.slice(page*rows,(page+1)*rows)) {
        const row=document.createElement('article');
        const name=document.createElement('h3');
        const tag=document.createElement('small');
        const desc=document.createElement('p');
        const link=document.createElement('a');
        const left=document.createElement('div');
        name.textContent=note.repository;
        if (!list.firstElementChild) {
            name.tabIndex=-1;
            const pageLabel=document.createElement('span');
            pageLabel.className='sr';
            pageLabel.textContent='Page '+(page+1)+' of '+pages+'. ';
            name.prepend(pageLabel);
        }
        tag.textContent=note.theme+' · '+(note.status==='Design input'?'Decision '+note.group:'Backlog '+note.status);
        desc.textContent=note.proposal;
        link.href=note.source;
        link.textContent='Line '+note.line+' ↗';
        link.setAttribute('aria-label','Open '+note.repository+' source at line '+note.line);
        left.append(name,tag);row.append(left,desc,link);list.append(row);
    }
}
for(const id of ['#find','#theme','#status']) $(id).addEventListener('input',()=>{page=0;showResearch();});
for(const id of ['#prev','#next']) $(id).addEventListener('click',()=>{
    page+=id==='#prev'?-1:1;
    showResearch();
    // The pager can leave the viewport or become disabled. Tab from the first
    // result heading to its source link after either direction of travel.
    const summary=$('.result-summary');
    if(summary.getBoundingClientRect().top < 0) summary.scrollIntoView({block:'start',behavior:'instant'});
    revealFocus($('#sources h3'));
});
for(const node of all('[data-icon]')) node.outerHTML=icon(node.dataset.icon);
chooseDevice('mac');
function applyDemoLink() {
    if(location.hash==='#phone-demo') {
        showScreen('mobile');
        $('#demo').scrollIntoView({block:'start',behavior:'instant'});
    }
}
draw();
showResearch();
applyDemoLink();
window.addEventListener('hashchange',applyDemoLink);
window.addEventListener('pageshow',e=>{ if(e.persisted) { resetDemo();applyDemoLink(); } });
