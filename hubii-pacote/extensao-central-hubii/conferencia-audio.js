// Documento offscreen: o áudio pertence à extensão, não à aba do Hubii.
let ctx;
async function tocar(tipo, vol) {
  ctx = ctx || new AudioContext();
  if (ctx.state !== 'running') {
    let timer;
    try {
      await Promise.race([ctx.resume(), new Promise((_, reject) => {
        timer = setTimeout(() => reject(new Error('Áudio indisponível')), 2000);
      })]);
    } finally { clearTimeout(timer); }
  }
  if (ctx.state !== 'running') throw new Error('Áudio suspenso');
    const t0 = ctx.currentTime + 0.01;
    // nota com subida e descida suaves (sem estalo); tipo de onda define o "timbre"
    const nota = (f, ini, dur, forma, alto, f2) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = forma; o.frequency.setValueAtTime(f, t0 + ini); if (f2) o.frequency.linearRampToValueAtTime(f2, t0 + ini + dur);
      const pico = alto * vol;
      g.gain.setValueAtTime(0.0001, t0 + ini); g.gain.exponentialRampToValueAtTime(pico, t0 + ini + 0.012);
      g.gain.setValueAtTime(pico, t0 + ini + dur * 0.6); g.gain.exponentialRampToValueAtTime(0.0001, t0 + ini + dur);
      o.connect(g); g.connect(ctx.destination); o.start(t0 + ini); o.stop(t0 + ini + dur + 0.02);
    };
    if (tipo === 'ok') { nota(1047, 0, 0.12, 'sine', 0.9); nota(1568, 0.1, 0.22, 'sine', 0.9); }            // "plim" (dó-sol, subindo)
    else if (tipo === 'rep') { nota(660, 0, 0.14, 'triangle', 0.9); nota(660, 0.22, 0.14, 'triangle', 0.9); } // dois toques médios
    else { nota(196, 0, 0.5, 'sine', 1); nota(392, 0, 0.5, 'sine', 0.25); }                               // um bipe grave e limpo (meio segundo)

}
chrome.runtime.onMessage.addListener((m, sender, responder) => {
  if (!m || m.central !== 'conferencia-audio-offscreen' || sender.id !== chrome.runtime.id || sender.tab) return;
  if (!['ok', 'rep', 'err'].includes(m.tipo) || ![1, 0.55, 0.25].includes(m.vol)) return;
  tocar(m.tipo, m.vol).then(() => responder({ ok: true }), () => responder({ ok: false }));
  return true;
});
