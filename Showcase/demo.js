// Only the fixed examples below enter the HTML templates. User input goes into
// form values or textContent and is never sent, persisted or added to the URL.
const $ = selector => document.querySelector(selector);
const all = selector => Array.from(document.querySelectorAll(selector));
const stage = $('#stage');
const displayName = () => $('#account').selectedOptions[0].text;
const projects = [
  {name:'Wallet Studio',code:'wallet',topic:'Personal finance',agent:'Codex',
   draft:'How can we show both balances clearly on a small screen?',
   request:'Which balance goes first?',owner:'You',
   question:'There’s room for one large number. Should we lead with the available balance or the total?',
   choices:['Show available, then total below','Show the total first','Show both side by side']},
  {name:'Atlas Studio',code:'atlas',topic:'Design library',agent:'Claude Code',
   draft:'Could recent designs be easier to find?',
   request:'Review the new start screen',owner:'Sam',
   question:'The new layout puts recent projects above templates. Would you like to review a preview first?',
   choices:['Show me a preview first','Keep the current layout','Explain the change']},
  {name:'Beacon API',code:'code',topic:'Offline messaging',agent:'Codex',
   draft:'Where can the phone keep a draft if the connection drops?',
   request:'What should happen offline?',owner:'Noor',
   question:'If the connection drops, should the form save the unfinished message or ask before clearing it?',
   choices:['Keep it as a draft','Ask before clearing','Explain the options']}
];
const verbs = ['Ask','Improve','Change','Review'];
const modeIcons = ['bubble','light','edit','check'];
const instructions = [
    'Explain how this project works in plain English. Point me to the relevant files. Leave the files unchanged.',
    'Suggest three useful improvements. Explain who each would help, what could go wrong and which files are involved. Leave the files unchanged.',
    'Show me the files you plan to change and wait for my approval. After approval, preserve unrelated work, make the smallest useful edit, run relevant checks and show me the result.',
    'Review the latest changes for bugs and privacy issues. Cite the affected files, rank findings by impact and tell me what still needs testing. Leave the files unchanged.'
];
const newAccount = () => ({selected:0,jobs:projects.map(p=>({
    draft:'',practice:false,example:p.draft,mode:0,choice:-1,custom:'',composing:false,
    owner:p.owner,answer:-1,prior:null
}))});
const createWork = () => {
    const state = {personal:newAccount(),study:newAccount()};
    state.personal.jobs[0].draft = projects[0].draft;
    return state;
};
let records = createWork();
let screen = 'draft', reviewing = null, previewing = false;
let local = localDefaults();
const workspace = () => records[$('#account').value];
const project = () => projects[workspace().selected];
const job = () => workspace().jobs[workspace().selected];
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
    mark('[data-screen]','screen',screen);
    stage.dataset.mode = screen;
    if (screen === 'local') drawLocal();
    else {
        const inbox = screen === 'team';
        stage.innerHTML = '<aside class="queue"><h3>'+(inbox?'Inbox':'Projects')+'</h3><div class="projects">'+
          projects.map((p,i)=>{
              const item = workspace().jobs[i];
              const note = inbox ? (item.answer>=0?'Replied':item.owner) :
                item.draft ? 'Draft · '+verbs[item.mode] : p.topic;
              return '<button type="button" data-project="'+i+'" aria-pressed="'+(workspace().selected===i)+'">'+
                '<span class="app-icon '+p.code+'">'+icon(p.code)+'</span>'+
                '<span>'+p.name+'<small>'+note+'</small></span></button>';
          }).join('')+'</div><p class="side-hint">'+icon(inbox?'inbox':'person')+
          (inbox?'Hand over a sample or try a reply. Your draft stays private.':'Switch from Personal to Study above, then come back to see the same draft.')+'</p></aside>'+
          '<div class="editor" id="editor"></div>';
        inbox ? drawTeam() : drawDraft();
    }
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
    return [draftText(item).trim(),instructions[item.mode]+' Stay in this project. Keep credentials and private data out of the response.'].filter(Boolean).join('\n\n');
}
function drawDraft() {
    const item = job();
    const nav = verbs.map((verb,i)=>'<button data-task="'+i+'" aria-pressed="'+(item.mode===i)+'">'+icon(modeIcons[i])+verb+'</button>').join('');
    const body = previewing
        ? '<div class="paper"><h4 tabindex="-1" id="full">Full request</h4><p id="preview"></p></div>'+
          '<div class="action-line"><button class="solid" data-act="edit">'+icon('edit')+'Keep editing</button><span>Nothing was sent.</span></div>'
        : '<h4>What do you want to do?</h4><div class="verbs" role="group" aria-label="Kind of request">'+nav+'</div>'+
        '<div class="draft"><div class="label"><label for="draftText">'+icon('edit')+(item.practice?'Example draft':'Your draft')+'</label><span id="counter"></span></div>'+
        '<textarea id="draftText" rows="3" maxlength="1000" autocomplete="off" spellcheck="false" placeholder="Try a sample question…" aria-describedby="draftNote"></textarea>'+
        '<div class="action-line"><button class="solid" data-act="preview">Preview request '+icon('forward')+'</button>'+
        '<button class="plain" data-act="example">'+icon(item.practice?'back':'light')+(item.practice?'My draft':'Use example')+'</button></div></div>'+
        '<p class="hint" id="draftNote">Practice only. '+(item.mode===2?'This request asks for approval before editing.':'This request asks Codex to leave files unchanged.')+'</p>';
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
            note.textContent = item.draft ? 'Draft · '+verbs[item.mode] : project().topic;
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
        const pending = workspace().jobs.some(entry=>entry.answer<0);
        const saved = pending ? 'Saved as an example.' : 'All example requests answered.';
        body = banner+'<p class="outgoing"></p><p class="hint" id="saved" tabindex="-1">'+saved+' Nothing was sent.</p>'+
          '<div class="action-line">'+
          (pending?'<button class="solid" data-act="advance">Next request '+icon('forward')+'</button>':'')+
          '<button class="'+(pending?'plain':'solid')+'" data-act="undo">'+icon('undo')+'Undo reply</button></div>';
    } else {
        const options = p.choices.map((choice,i)=>'<button class="reply" aria-pressed="'+(item.choice===i)+'" data-choice="'+i+'"><span class="tick">'+(item.choice===i?icon('check'):'')+'</span>'+choice+'</button>').join('');
        const composer = '<div class="draft custom"><div class="label"><label for="customReply">'+icon('edit')+'Your reply</label><span id="limit"></span></div>'+
           '<textarea id="customReply" maxlength="500" autocomplete="off" spellcheck="false" rows="3" placeholder="Type a sample reply…" aria-describedby="replyHint"></textarea>'+
           '<p class="hint" id="replyHint">Examples only. Keep private details out.</p></div>';
        body = '<div class="owner"><span>'+icon('person')+'With '+(item.owner==='You'?'you':item.owner)+'</span>'+
           (workspace().selected===0?'<span class="priority">'+icon('flag')+'Urgent</span>':'')+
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
    reviewing = {kind,text:currentReply(item),composing:item.composing,account:$('#account').value,idx:workspace().selected,choice:item.choice,owner:item.owner,to:item.owner==='You'?'Sam':'You'};
    draw('#review');
}
function commitReview() {
    const r = reviewing, item = job();
    reviewing = null;
    if (!r || r.account!==$('#account').value || r.idx!==workspace().selected ||
        r.composing!==item.composing || r.text!==currentReply(item) || r.choice!==item.choice || r.owner!==item.owner || item.answer>=0) {
        draw(null,'This example changed. Review it again.'); return;
    }
    if (r.kind==='assign') {
        item.prior=item.owner; item.owner=r.to;
        draw('[data-act="assign"]','Example reassigned to '+item.owner+'. Your draft has stayed with you.');
    } else if (r.kind==='reply' && r.text) {
        item.answer=item.composing ? project().choices.length : r.choice;
        item.savedText=r.text;
        draw('#saved','Reply saved in the demo.');
    }
}
function resetPending() {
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
function resetDemo() {
    records = createWork();
    $('#account').value='personal';
    local=localDefaults();
    showScreen('draft');
    status('Demo reset. The original examples are back.');
}
for (const button of all('[data-screen]')) button.addEventListener('click',()=>showScreen(button.dataset.screen));
$('#account').addEventListener('change',()=>{
    resetPending();
    draw(null,displayName()+' example selected. Your other drafts stay separate.');
});
$('#reset').addEventListener('click',resetDemo);
stage.addEventListener('click',event=>{
    const b=event.target.closest('button');
    if (!b || b.disabled) return;
    const data=b.dataset;
    const selected=workspace();
    const item=job();
    if (data.project!==undefined) {
        selected.selected=Number(data.project);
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
            const pending = selected.jobs.findIndex(j=>j.answer<0);
            if(pending<0){ draw('#saved');break; }
            selected.selected=pending;
            draw('[data-project="'+pending+'"]',project().name+' selected.');
            break;
          }
          default: localAction(data.act);
        }
    }
});
