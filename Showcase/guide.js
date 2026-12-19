const gallery = {
    mac:{name:'Mac',art:$('#screenshot').src,title:'Pick the project and the account.',alt:'Mac workspace with a project list, selected account and an unsent draft.',
        steps:['Search local folders, linked chats or cloud shortcuts.','Switch account names without mixing the drafts for the same project.','Check the full request before copying or opening Codex.']},
    phone:{name:'iPhone',art:PHONE_SHOT,title:'Answer with one hand.',alt:'iPhone practice screen showing the reply options and bottom review button.',
        steps:['Read the question and check who owns it.','Pick a short reply or type your own. Review stays just above the keyboard.','Save a sample reply, undo it or move on to the next request.']},
    pad:{name:'iPad',art:PAD_SHOT,title:'Keep the queue in view.',alt:'iPad simulator with the example project inbox and a recommended request beside it.',
        steps:['Filter by owner, project, agent or urgency.','See a suggested next request based on the current filters.','Expand a conversation to focus, then bring the queue back.']}
};
function chooseDevice(device) {
    const entry=gallery[device];
    mark('[data-device]','device',device);
    $('#gallery').dataset.device=device;
    $('#screenshot').src=entry.art;
    $('#screenshot').alt=entry.alt;
    $('#captions').innerHTML='<p class="eyebrow">'+entry.name+' · '+(device==='mac'?'Mac preview':'Simulator')+'</p><h3>'+entry.title+'</h3>'+
        '<ol>'+entry.steps.map(s=>'<li>'+s+'</li>').join('')+'</ol>'+
        '<p class="hint">'+(device==='mac'?'Mac app with example project data.':'Shared SwiftUI screens in the practice test app. Team messages stay in the preview.')+'</p>';
}
for (const btn of all('[data-device]')) btn.addEventListener('click',()=>chooseDevice(btn.dataset.device));
$('.zoom').addEventListener('click',()=>{
    const selected=gallery[$('#gallery').dataset.device];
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
draw();
showResearch();
window.addEventListener('pageshow',e=>{ if(e.persisted) resetDemo(); });
