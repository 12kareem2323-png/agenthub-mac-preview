// Only the fixed examples below enter the HTML templates. User input goes into
// form values or textContent and is never sent, persisted or added to the URL.
const $ = selector => document.querySelector(selector);
const all = selector => Array.from(document.querySelectorAll(selector));
const stage = $('#stage');
const displayName = () => $('#account').selectedOptions[0].text;
const projects = [
  {name:'Wallet Studio',code:'wallet',topic:'Personal finance',agent:'Codex',
   draft:'Could we still show both balances if someone increases the text size?',
   request:'Which balance goes first?',owner:'You',
   question:'There’s room for one large number. Should we lead with the available balance or the total?',
   choices:['Show available, then total below','Show the total first','Show both side by side']},
  {name:'Atlas Studio',code:'atlas',topic:'Design library',agent:'Claude Code',
   draft:'Could recent designs be easier to find?',
   request:'Review the new start screen',owner:'Sam',
   question:'The new layout puts recent projects above templates. Would you like to review a preview first?',
   choices:['Show me a preview first','Keep the current layout','Explain the change']},
  {name:'Beacon API',code:'code',topic:'Offline drafts',agent:'Codex',
   draft:'Where can the phone keep a draft if the connection drops?',
   request:'What should happen offline?',owner:'Noor',
   question:'If the connection drops, should the form save the unfinished message or ask before clearing it?',
   choices:['Keep it as a draft','Ask before clearing','Explain the options']}
];
const verbs = ['Ask','Improve','Change','Review'];
const modeIcons = ['bubble','light','edit','check'];
const tips = [
    'Explain the project without editing files.',
    'Ask for three improvements, who they help and what could go wrong.',
    'Ask to see the files first. Changes need your approval.',
    'Ask for a review of the changes, risks and tests still needed.'
];
// Reading an inbox item must not change which draft you return to.
const newAccount = () => ({draft:0,team:0,phone:mobileWorkspace(),jobs:projects.map(p=>({
    draft:'',practice:false,example:p.draft,mode:0,choice:-1,custom:'',composing:false,
    owner:p.owner,answer:-1,prior:null
}))});
const createWork = () => {
    const state = {personal:newAccount(),study:newAccount()};
    state.personal.jobs[0].draft = 'Can both balances fit on a small screen?';
    return state;
};
let records = createWork();
let screen = 'draft', reviewing = null, previewing = false;
let local = localDefaults();
const workspace = () => records[$('#account').value];
const selection = () => workspace()[screen];
const project = () => projects[selection()];
const job = () => workspace().jobs[selection()];
const mine = item => item.answer<0 && item.owner==='You';
function nextRequest() {
    const jobs=workspace().jobs;
    const own=jobs.findIndex(mine);
    return own>=0 ? own : jobs.findIndex(item=>item.answer<0);
}
function localDefaults() { return {ram:16,intel:false,pressure:false,step:'ready',permission:false}; }
function status(message) { $('#feedback').textContent = message; }
function mark(buttons,key,value) {
    for (const b of all(buttons)) b.setAttribute('aria-pressed',String(b.dataset[key]===value));
}
// Restore keyboard focus after replacing a panel. Keep the current scroll
// position when the control is already visible, including on a short phone.
function revealFocus(target) {
    if (!target) return;
    target.focus({preventScroll:true});
    const box=target.getBoundingClientRect();
    const height=document.documentElement.clientHeight;
    if (box.top<8 || box.bottom>height-8) {
        target.scrollIntoView({block:box.height>height-16?'start':'center',behavior:'instant'});
    }
}
function draw(focus,notify) {
    const state=workspace();
    const open=state.jobs.filter(item=>item.answer<0).length;
    const assigned=state.jobs.filter(mine).length;
    $('#inboxSummary').textContent=open ? open+' open · '+assigned+' for you' : 'All answered';
    $('#draftSummary').textContent=screen==='draft' ? 'Preview a draft' : projects[state.draft].name;
    const phoneCount=state.phone.added.size;
    $('#phoneSummary').textContent=phoneCount ? phoneCount+(phoneCount===1?' project':' projects') : 'Try a transfer';
    mark('[data-screen]','screen',screen);
    const previous=stage.dataset.mode;
    stage.dataset.mode = screen;
    if (screen === 'local') drawLocal();
    else if (screen === 'mobile') drawMobile();
    else {
        const inbox = screen === 'team';
        stage.innerHTML = '<aside class="queue"><h3>'+(inbox?'Inbox':'Projects')+'</h3><div class="projects">'+
          projects.map((p,i)=>{
              const item = state.jobs[i];
              const note = inbox ? (item.answer>=0?'Replied':mine(item)?'For you':'With '+item.owner) :
                item.practice ? 'Example · '+verbs[item.mode] : item.draft ? 'Draft · '+verbs[item.mode] : p.topic;
              return '<button type="button" data-project="'+i+'" aria-pressed="'+(selection()===i)+'">'+
                '<span class="app-icon '+p.code+'">'+icon(p.code)+'</span>'+
                '<span>'+p.name+'<small'+(inbox && mine(item)?' class="mine"':'')+'>'+note+'</small></span></button>';
          }).join('')+'</div><p class="side-hint">'+icon(inbox?'inbox':'person')+
          (inbox?'Try a handoff or review a reply. Your Mac draft stays separate.':'Switch accounts above, then come back. Each account keeps its own draft for this project.')+'</p></aside>'+
          '<div class="editor" id="editor"></div>';
        inbox ? drawTeam() : drawDraft();
    }
    // Keep the editor still when selecting a reply or changing a setting.
    stage.classList.toggle('enter',previous!==screen);
    status(notify || '');
    if (focus) revealFocus(stage.querySelector(focus));
}
function headerFor(name) {
    const p = project();
    return '<div class="project-head"><span class="app-icon '+p.code+'">'+icon(p.code)+'</span>'+
            '<div><h3>'+p.name+'</h3><p>'+name+' · '+displayName()+'</p></div></div>';
}
const draftText = item => item.practice ? item.example : item.draft;
function fullRequest() {
    const item = job();
    return [draftText(item).trim(),REQUEST_TEMPLATES[item.mode]].filter(Boolean).join('\n\n');
}
function drawDraft() {
    const item = job();
    const nav = verbs.map((verb,i)=>'<button data-task="'+i+'" aria-pressed="'+(item.mode===i)+'"'+(item.mode===i?' aria-describedby="draftNote"':'')+'>'+icon(modeIcons[i])+verb+'</button>').join('');
    const body = previewing
        ? '<div class="paper"><h4 tabindex="-1" id="full">Full request</h4><p id="preview"></p>'+
          '<p class="hint">'+icon('lock')+' Nothing was sent. Your draft stays here.</p></div>'+
          '<div class="action-line"><button class="solid" data-act="to-team">Try the inbox '+icon('forward')+'</button>'+
          '<button class="plain" data-act="edit">'+icon('edit')+'Keep editing</button></div>'
        : '<div class="verbs" role="group" aria-label="Kind of request">'+nav+'</div>'+
        '<p class="hint" id="draftNote">'+tips[item.mode]+'</p>'+
        '<div class="draft"><div class="label"><label for="draftText">'+icon('edit')+(item.practice?'Example draft':'Your draft')+'</label><span id="counter"></span></div>'+
        '<textarea id="draftText" rows="3" maxlength="1000" autocomplete="off" spellcheck="false" placeholder="Try a sample question…" aria-describedby="draftNote"></textarea>'+
        '<div class="action-line"><button class="solid" data-act="preview">Preview request '+icon('forward')+'</button>'+
        '<button class="plain" data-act="example">'+icon(item.practice?'back':'light')+(item.practice?'My draft':'Use example')+'</button></div></div>';
    $('#editor').innerHTML = headerFor('OpenAI Codex')+body;
    if (previewing) $('#preview').textContent = fullRequest();
    else {
        const field = $('#draftText');
        field.value = draftText(item);
        const update = () => {
            if (item.practice) item.example=field.value;
            else item.draft = field.value;
            $('#counter').textContent = field.value.length+' / 1,000';
            const note = $('.projects [aria-pressed="true"] small');
            note.textContent = item.practice ? 'Example · '+verbs[item.mode] : item.draft ? 'Draft · '+verbs[item.mode] : project().topic;
        };
        update();
        field.addEventListener('input',update);
    }
}
function currentReply(item) {
    return item.composing ? item.custom.trim() : project().choices[item.choice] || '';
}
function drawTeam() {
    const p = project(), item = job();
    const banner = '<div class="bubble"><h4>'+p.request+'</h4><p>'+p.question+'</p></div>';
    let body;
    if (reviewing) {
        const assigning = reviewing.kind === 'assign';
        body = '<div class="paper"><h4 tabindex="-1" id="review">'+(assigning?'Review handoff':'Review reply')+'</h4>'+
          '<p>'+p.request+'</p><strong id="reviewBody"></strong>'+
          '<p class="hint">This only changes the example for '+displayName()+'. No messages or permissions are sent.</p></div>'+
          '<div class="action-line"><button class="solid" data-act="commit">'+icon('check')+(assigning?'Assign in demo':'Save sample reply')+'</button>'+
          '<button class="plain" data-act="back">Go back</button></div>';
    } else if (item.answer>=0) {
        const pending = nextRequest()>=0;
        const saved = pending ? 'Saved as an example.' : 'All example requests answered.';
        body = banner+'<p class="outgoing"></p><p class="hint" id="saved" tabindex="-1">'+saved+' Nothing was sent.</p>'+
          '<div class="action-line saved-actions">'+
          (pending?'<button class="solid" data-act="advance">Next request '+icon('forward')+'</button>':'')+
          '<button class="'+(pending?'plain':'solid')+'" data-act="to-local">'+icon('cpu')+'Try Local AI</button>'+
          '<button class="plain" data-act="undo">'+icon('undo')+'Undo reply</button></div>';
    } else {
        const options = p.choices.map((choice,i)=>'<button class="reply" aria-pressed="'+(item.choice===i)+'" data-choice="'+i+'"><span class="tick">'+(item.choice===i?icon('check'):'')+'</span>'+choice+'</button>').join('');
        const composer = '<div class="draft custom"><div class="label"><label for="customReply">'+icon('edit')+'Your reply</label><span id="limit"></span></div>'+
           '<textarea id="customReply" maxlength="500" autocomplete="off" spellcheck="false" rows="3" placeholder="Type a sample reply…" aria-describedby="replyHint"></textarea>'+
           '<p class="hint" id="replyHint">Examples only. Keep private details out.</p></div>';
        body = '<div class="owner"><span>'+icon('person')+(mine(item)?'Assigned to you':'With '+item.owner)+'</span>'+
           (selection()===0?'<span class="priority">'+icon('flag')+'Urgent</span>':'')+
           '<button class="plain" data-act="assign">'+(item.prior?'Undo handoff':item.owner==='You'?'Hand to Sam':'Assign to me')+'</button></div>'+
           banner+(item.composing ? composer : '<div class="choices" role="group" aria-label="Choose a sample reply">'+options+'</div>')+
           '<div class="action-line team-actions"><button class="solid" data-act="reply" '+(!currentReply(item)?'disabled':'')+'>Review reply '+icon('forward')+'</button>'+
           '<button class="plain" data-act="compose">'+icon(item.composing?'bubble':'edit')+
           (item.composing?'Quick replies':item.custom?'My reply':'Write a reply')+'</button></div>';
    }
    $('#editor').innerHTML = headerFor(p.agent)+body;
    if (reviewing) {
        $('#reviewBody').textContent=reviewing.kind==='assign' ? item.owner+' → '+reviewing.to : reviewing.text;
    } else if(item.answer>=0) {
        $('.outgoing').textContent=item.savedText;
    } else if(item.composing) {
        const field=$('#customReply');
        field.value=item.custom;
        const update=()=>{
            item.custom=field.value;
            $('#limit').textContent=item.custom.length+' / 500';
            $('[data-act="reply"]').disabled=!currentReply(item);
        };
        update();
        field.addEventListener('input',update);
    }
}
function beginReview(kind) {
    const item = job();
    reviewing = {kind,text:currentReply(item),composing:item.composing,account:$('#account').value,idx:selection(),choice:item.choice,owner:item.owner,to:item.owner==='You'?'Sam':'You'};
    draw('#review');
}
function commitReview() {
    const r = reviewing, item = job();
    reviewing = null;
    if (!r || r.account!==$('#account').value || r.idx!==selection() ||
        r.composing!==item.composing || r.text!==currentReply(item) || r.choice!==item.choice || r.owner!==item.owner || item.answer>=0) {
        draw(null,'This example changed. Review it again.'); return;
    }
    if (r.kind==='assign') {
        item.prior=item.owner; item.owner=r.to;
        draw('[data-act="assign"]','Example reassigned to '+(item.owner==='You'?'you':item.owner)+'. Your draft stays with you.');
    } else if (r.kind==='reply' && r.text) {
        item.answer=item.composing ? project().choices.length : r.choice;
        item.savedText=r.text;
        draw('#saved');
    }
}
function resetPending() {
    closeSampleCode();
    mobileStep='list';
    previewing=false;
    reviewing=null;
    local.step='ready';
    local.permission=false;
}
function showScreen(value) {
    resetPending();
    screen=value;
    draw();
}
function continueTo(value) {
    if (value==='team') {
        const next=nextRequest();
        if (next>=0) workspace().team=next;
    }
    showScreen(value);
    $('#demo').scrollIntoView({block:'start',behavior:'instant'});
    revealFocus($('[data-screen="'+value+'"]'));
}
function resetDemo() {
    records = createWork();
    $('#account').value='personal';
    local=localDefaults();
    showScreen('draft');
    status('Demo reset. The original examples are back.');
}
for (const button of all('[data-screen]')) button.addEventListener('click',()=>{
    if (button.dataset.screen!==screen) showScreen(button.dataset.screen);
});
$('#account').addEventListener('change',()=>{
    resetPending();
    draw(null,displayName()+' example selected. Your other drafts stay separate.');
});
$('#reset').addEventListener('click',resetDemo);
stage.addEventListener('click',event=>{
    const b=event.target.closest('button');
    if (!b || b.disabled) return;
    const data=b.dataset;
    if(screen==='mobile') { mobileAction(data);return; }
    const selected=workspace();
    const item=job();
    if (data.project!==undefined) {
        if (selection()===Number(data.project)) return;
        selected[screen]=Number(data.project);
        resetPending();
        draw('[data-project="'+data.project+'"]',project().name+' selected.');
    } else if(data.task!==undefined) {
        item.mode = Number(data.task);
        draw('[data-task="'+item.mode+'"]');
    } else if(data.choice!==undefined) {
        item.choice = Number(data.choice);
        draw('[data-choice="'+item.choice+'"]');
    } else if(data.act) {
        switch(data.act) {
          case 'to-team': continueTo('team');break;
          case 'to-local': continueTo('local');break;
          case 'to-draft': continueTo('draft');break;
          case 'preview': previewing=true;draw('#full');break;
          case 'edit': previewing=false;draw('#draftText');break;
          case 'example':
            item.practice=!item.practice;
            draw('#draftText',item.practice?'Trying an example. Your draft is kept separately.':'Back to your own draft.');break;
          case 'compose':
            item.composing=!item.composing;
            draw(item.composing?'#customReply':'[data-act="compose"]',item.composing?'Type an example reply. Nothing is sent.':'Your own text is kept separately.');break;
          case 'assign':
            if(item.prior){ item.owner=item.prior;item.prior=null;draw('[data-act="assign"]','Handoff undone.'); }
            else beginReview('assign');
            break;
          case 'reply': if(currentReply(item)) beginReview('reply');break;
          case 'back': {
            const origin=reviewing?.kind==='assign'?'assign':'reply';
            reviewing=null;
            draw('[data-act="'+origin+'"]');
            break;
          }
          case 'commit': commitReview();break;
          case 'undo': item.answer=-1;item.savedText='';draw('[data-act="reply"]','Example undone. Your reply is still here.');break;
          case 'advance': {
            const pending = nextRequest();
            if(pending<0){ draw('#saved');break; }
            selected.team=pending;
            draw('[data-project="'+pending+'"]',project().name+' selected.');
            break;
          }
          default: localAction(data.act);
        }
    }
});
