// Hardware-only example. The native app reads real pressure, disk and power.
// MODEL_PROFILES is generated from the app's Swift catalogue during the build.
function exampleModel() {
    return MODEL_PROFILES.filter(p=>p.ram<=local.ram && (!local.intel||p.budget<=4096)).at(-1);
}
function byteSize(n) { return n<1e9 ? (n/1e6).toFixed(1)+' MB' : (n/1e9).toFixed(2)+' GB'; }
function drawLocal() {
    const p=exampleModel();
    const ready = local.step==='ready';
    const active = local.step==='suggestion';
    const paused = local.pressure;
    const options = [8,16,24,32,64,128,512].map(r=>'<option value="'+r+'" '+(r===local.ram?'selected':'')+'>'+r+' GB</option>').join('');
    stage.innerHTML='<aside class="queue model"><h3>Example Mac</h3>'+
      '<label>Memory<select id="ram">'+options+'</select></label>'+
      '<label>Processor<select id="chip"><option value="apple">Apple silicon</option><option value="intel" '+(local.intel?'selected':'')+'>Intel</option></select></label>'+
      '<label class="toggle"><input type="checkbox" id="pressure" '+(paused?'checked':'')+'>High memory pressure</label>'+
      '<p class="hint">These are sample settings. This page cannot read your hardware.</p></aside>'+
      '<div class="editor"><div class="project-head"><span class="app-icon atlas">'+icon('cpu')+'</span><div><h3>Codex limit reached</h3><p>Simulation · '+displayName()+'</p></div></div>'+
      '<div class="note"><strong>Summarise this example</strong><p>The team moved the wallet review to Friday at 10 am. Sam will check the offline screen before the meeting.</p></div>'+
      '<div class="model-result"><div><small>Suggested size</small><strong>Qwen3 '+p.id.toUpperCase()+'</strong></div>'+
      '<div><small>File size</small><strong>'+byteSize(p.size)+'</strong></div>'+
      '<div><small>Memory budget</small><strong>'+byteSize(p.budget*1048576)+'</strong></div></div>'+
      (paused ? '<div class="notice"><strong>Local work paused</strong><p>Keep the draft. The Mac needs free memory before a model can run.</p></div>'
      : active ? '<div class="suggestion"><strong tabindex="-1" id="result">Example AI suggestion · Check first</strong><p>Wallet review is Friday at 10 am. Sam will check the offline screen beforehand.</p><button class="plain" data-act="again">'+icon('undo')+'Start over</button></div>'
      : ready ? '<label class="toggle"><input id="consent" type="checkbox" '+(local.permission?'checked':'')+'>Allow this sample task once</label>'+
        '<div class="action-line"><button class="solid" data-act="simulate" '+(local.permission?'':'disabled')+'>'+icon('light')+'Simulate fallback</button>'+
        '<button class="plain" data-act="decline">Skip download</button></div>'
      : '<div class="notice"><strong tabindex="-1" id="held">Draft kept. Local AI is off.</strong><p>No model was requested. You can still edit by hand.</p><button class="plain" data-act="again">Choose again</button></div>')+
      '<p class="hint">The output is a prepared example. In AgentHub, installation requires confirmation, disk space and a SHA-256 check. The Mac can suggest a smaller model when busy.</p></div>';
    $('#ram').onchange=e=>{local.ram=Number(e.target.value);switchHardware('ram');};
    $('#chip').onchange=e=>{local.intel=e.target.value==='intel';switchHardware('chip');};
    $('#pressure').onchange=e=>{local.pressure=e.target.checked;switchHardware('pressure');};
    const consent=$('#consent');
    if(consent) consent.onchange=()=>{
        local.permission=consent.checked;
        $('[data-act="simulate"]').disabled=!local.permission;
    };
}
function switchHardware(what) {
    resetPending();
    draw('#'+what,local.pressure?'Memory pressure is high. Local work is paused.':'New example settings. Check the suggested size before continuing.');
}
function localAction(action) {
    if (screen!=='local') return;
    if (action==='simulate' && local.permission && !local.pressure && local.step==='ready') {
        local.step='suggestion';local.permission=false;
        draw('#result','Example only. Nothing ran on your device.');
    } else if(action==='decline') {
        local.step='skipped';local.permission=false;
        draw('#held','No download. Your example is still here.');
    } else if(action==='again') {
        resetPending();draw('#consent');
    }
}
