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
    const finish = '<div class="action-line"><button class="solid" data-act="to-draft">'+icon('back')+'Back to draft</button>'+
      '<button class="plain" data-act="again">'+icon('undo')+(active?'Start over':'Choose again')+'</button></div>';
    const options = [8,16,24,32,64,128,512].map(r=>'<option value="'+r+'" '+(r===local.ram?'selected':'')+'>'+r+' GB</option>').join('');
    stage.innerHTML='<aside class="queue model"><h3>Example Mac</h3>'+
      '<label>Memory<select id="ram">'+options+'</select></label>'+
      '<label>Processor<select id="chip"><option value="apple">Apple silicon</option><option value="intel" '+(local.intel?'selected':'')+'>Intel</option></select></label>'+
      '<label class="toggle"><input type="checkbox" id="pressure" '+(paused?'checked':'')+'>High memory pressure</label>'+
      '<p class="hint">Example settings only. This demo can’t read your Mac’s hardware.</p></aside>'+
      '<div class="editor"><div class="project-head"><span class="app-icon atlas">'+icon('cpu')+'</span><div><h3>Try a local summary</h3><p>Simulated Codex limit · '+displayName()+'</p></div></div>'+
      '<div class="note"><strong>Summarise this example</strong><p>The team moved the wallet review to Friday at 10 am. Sam will check the offline screen before the meeting.</p></div>'+
      '<div class="model-result"><div><small>Suggested size</small><strong>Qwen3 '+p.id.toUpperCase()+'</strong></div>'+
      '<div><small>File size</small><strong>'+byteSize(p.size)+'</strong></div>'+
      '<div><small>Memory budget</small><strong>'+byteSize(p.budget*1048576)+'</strong></div></div>'+
      (paused ? '<div class="notice"><strong>Local work paused</strong><p>The Mac needs free memory. Turn off high memory pressure to continue the example.</p></div>'
      : active ? '<div class="suggestion"><strong tabindex="-1" id="result">Sample summary · Check before use</strong><p>Wallet review is Friday at 10 am. Sam will check the offline screen beforehand.</p></div>'+finish
      : ready ? '<label class="toggle"><input id="consent" type="checkbox" '+(local.permission?'checked':'')+'>Allow this sample task once</label>'+
        '<div class="action-line"><button class="solid" data-act="simulate" '+(local.permission?'':'disabled')+'>'+icon('light')+'Show sample summary</button>'+
        '<button class="plain" data-act="decline">Skip download</button></div>'
      : '<div class="notice"><strong tabindex="-1" id="held">Draft kept. Local AI is off.</strong><p>No download. You can still edit by hand.</p></div>'+finish)+
      '<p class="hint">This demo uses a prepared summary. No model runs or downloads. The Mac app checks disk space and verifies the model before use.</p></div>';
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
        draw('#result');
    } else if(action==='decline') {
        local.step='skipped';local.permission=false;
        draw('#held');
    } else if(action==='again') {
        resetPending();draw('#consent');
    }
}
