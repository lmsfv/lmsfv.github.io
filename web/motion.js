/* LMSFV Gestión — sistema de movimiento: entradas escalonadas al cambiar de pantalla, indicador del menú,
   contadores animados, modales/toasts con transición. Respeta "reducir movimiento". */
(function(){
  const reduce=()=>window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let lastKey=null;
  const M={
    /* Llamar después de pintar una vista: anima solo cuando cambia la vista/pestaña, no en cada refresco de datos */
    entrada(key){ const app=document.getElementById('app'); if(!app) return; if(reduce()){ lastKey=key; return; }
      if(key===lastKey) return; lastKey=key;
      const kids=[...app.children].filter(el=>!el.classList.contains('vista-bar'));
      kids.slice(0,14).forEach((el,i)=>{ el.classList.remove('m-in'); void el.offsetWidth; el.style.setProperty('--d',(i*45)+'ms'); el.classList.add('m-in'); el.addEventListener('animationend',()=>{ el.classList.remove('m-in'); el.style.removeProperty('--d'); },{once:true}); });
      app.querySelectorAll('.tbl table tr').forEach((tr,i)=>{ if(i>24) return; tr.style.setProperty('--d',(120+i*22)+'ms'); tr.classList.add('m-row'); tr.addEventListener('animationend',()=>{ tr.classList.remove('m-row'); tr.style.removeProperty('--d'); },{once:true}); });
      this.contadores(app);
    },
    /* Cifras de los indicadores suben desde cero (una vez por entrada) */
    contadores(root){ if(reduce()) return; root.querySelectorAll('.card.kpi b').forEach(b=>{ const raw=b.childNodes[0]; if(!raw||raw.nodeType!==3) return; const txt=raw.textContent; const m=txt.match(/^(L\s?)?(-?[\d,]+)(\.\d+)?$/); if(!m) return; const neg=m[2].startsWith('-'); const target=Number(m[2].replace(/[^0-9]/g,'')); if(!target||target>1e9) return; const dec=m[3]||''; const pre=(m[1]||'')+(neg?'-':''); const t0=performance.now(), dur=650; const step=now=>{ const k=Math.min(1,(now-t0)/dur); const e=1-Math.pow(1-k,3); raw.textContent=pre+Math.round(target*e).toLocaleString('en-US')+dec; if(k<1) requestAnimationFrame(step); else raw.textContent=txt; }; requestAnimationFrame(step); }); },
    /* Indicador deslizante del menú lateral */
    indicador(){ const nav=document.querySelector('#side nav'); if(!nav) return; let ind=nav.querySelector('.nav-ind'); const on=nav.querySelector('a.on'); if(!on){ if(ind) ind.style.opacity='0'; return; } if(!ind){ ind=document.createElement('span'); ind.className='nav-ind'; nav.prepend(ind); ind.style.top=on.offsetTop+'px'; ind.style.height=on.offsetHeight+'px'; } requestAnimationFrame(()=>{ ind.style.opacity='1'; ind.style.top=on.offsetTop+'px'; ind.style.height=on.offsetHeight+'px'; }); },
    /* Pestañas: indicador que se desliza bajo la pestaña activa */
    tabs(root){ (root||document).querySelectorAll('.tabs').forEach(t=>{ const on=t.querySelector('button.on'); if(!on) return; let ind=t.querySelector('.tab-ind'); if(!ind){ ind=document.createElement('span'); ind.className='tab-ind'; t.prepend(ind); } const r=on.getBoundingClientRect(), tr=t.getBoundingClientRect(); ind.style.width=r.width+'px'; ind.style.transform=`translateX(${r.left-tr.left+t.scrollLeft}px)`; }); },
    pulso(root){ (root||document).querySelectorAll('.sem.r,.sem.p').forEach(s=>s.classList.add('pulse')); }
  };
  window.Motion=M;
  window.addEventListener('resize',()=>{ M.indicador(); M.tabs(); });
})();
