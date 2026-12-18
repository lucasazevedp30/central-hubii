const assert = require('node:assert/strict');
const fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const ext = path.join(__dirname, '../hubii-pacote/extensao-central-hubii');
const source = name => fs.readFileSync(path.join(ext, name), 'utf8');
const plain = v => JSON.parse(JSON.stringify(v));
const manifest = JSON.parse(source('manifest.json'));
assert.ok(manifest.permissions.includes('offscreen'));
assert.ok(source('conferencia-audio.html').includes('src="conferencia-audio.js"'));
assert.ok(!source('conferir.js').includes('AudioContext'));
let receiver, handler, created=0, opened=false, failCreation=false, race=false, sent=[], notes=[];
class AudioContext {
  constructor(){this.currentTime=10;this.state='suspended';this.destination={};}
  async resume(){this.state='running';}
  createOscillator(){
    const n={}; notes.push(n);
    return {set type(x){n.type=x;},frequency:{setValueAtTime(f,t){n.f=f;n.start=t;}},
      connect(){},start(){},stop(t){n.stop=t;}};
  }
  createGain(){return {gain:{setValueAtTime(){},exponentialRampToValueAtTime(v){if(v>0.0001)notes.at(-1).gain=v;}},connect(){}};}
}
const relay=(fn,m,s)=>new Promise(r=>{if(fn(m,s,r)!==true) r(undefined);});
vm.runInNewContext(source('conferencia-audio.js'), {AudioContext, setTimeout,clearTimeout,chrome:{runtime:{id:'test',onMessage:{addListener:f=>receiver=f}}}});
const workerSrc=source('background.js').split('// Conferência: os bipes')[1];
const runtime={getURL:p=>'chrome-extension://test/'+p,getContexts:async()=>opened?[{}]:[],
  sendMessage:async m=>{if(race){race=false;opened=false;throw new Error('Receiving end does not exist');}
    sent.push(plain(m));return relay(receiver,m,{id:'test'});},
  onMessage:{addListener:f=>handler=f}};
vm.runInNewContext('// Conferência: os bipes'+workerSrc,{chrome:{runtime,offscreen:{createDocument:async o=>{
  assert.deepEqual(plain(o.reasons),['AUDIO_PLAYBACK']);assert.equal(o.url,'conferencia-audio.html');
  if(failCreation) throw Error('erro'); created++;await new Promise(r=>setTimeout(r,5));opened=true;
}}}});
const hub={tab:{id:1,mutedInfo:{muted:true}},frameId:0,origin:'https://hub.hubii.co'};
const request=(tipo,vol,s=hub)=>relay(handler,{central:'conferencia-audio',tipo,vol},s);
(async()=>{
  const both=await Promise.all([request('ok',1),request('rep',0.55)]);
  assert.ok(both.every(x=>x.ok)); assert.equal(created,1);
  assert.deepEqual(notes.map(n=>n.f),[1047,1568,660,660]);
  assert.deepEqual(notes.map(n=>n.type),['sine','sine','triangle','triangle']);
  assert.equal(notes[0].gain,0.9); assert.equal(notes[2].gain,0.9*0.55);
  opened=false;assert.ok((await request('err',0.25)).ok);assert.equal(created,2);
  assert.deepEqual(notes.slice(-2).map(n=>n.f),[196,392]);assert.equal(notes.at(-2).gain,0.25);
  race=true;assert.ok((await request('ok',1)).ok);assert.equal(created,3);
  for (const [t,v,s] of [['err',0,hub],['bad',1,hub],['ok',1,{...hub,origin:'https://onehub.onepet.com.br'}]]) {
    assert.equal((await request(t,v,s)).ok,false);
  }
  opened=false; failCreation=true;assert.equal((await request('ok',1)).ok,false);
  failCreation=false;assert.ok((await request('ok',1)).ok);
  // O script da página respeita volume zero e encaminha os três bipes, sem criar áudio na aba.
  let volume='0', msgs=[], aviso={textContent:''}, response={ok:true};
  const cs=source('conferir.js').split('// interpreta o que foi bipado')[0]+'\nwindow.bip=bip;})();';
  const c={window:{},localStorage:{getItem:()=>volume},document:{getElementById:()=>aviso},
    chrome:{runtime:{sendMessage:async m=>{msgs.push(plain(m));return response;}}}};
  vm.runInNewContext(cs,c);c.window.bip('ok');assert.equal(msgs.length,0);
  volume='0.55';for(const t of ['ok','rep','err'])c.window.bip(t);
  assert.deepEqual(msgs.map(m=>[m.tipo,m.vol]),[['ok',0.55],['rep',0.55],['err',0.55]]);
  await Promise.resolve();response={ok:false};c.window.bip('ok');await Promise.resolve();
  assert.equal(aviso.textContent,'Som indisponível');
  console.log('OK: três timbres e volumes, aba silenciada simulada, criação concorrente, reabertura, corrida, validação, silêncio e erro visível.');
})().catch(e=>{console.error(e);process.exitCode=1;});
