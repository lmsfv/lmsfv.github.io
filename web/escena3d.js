/* LMSFV Gestión — escena 3D "estadio de noche": cancha en perspectiva, balón flotante y luz de reflectores.
   Se carga Three.js (CDN) solo cuando hace falta; si no se puede, no pasa nada (queda el fondo de CSS). */
(function(){
  const CDN='https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js';
  let loading=null; const activas=new Map();
  const reduce=()=>window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  function cargar(){ if(window.THREE) return Promise.resolve(); if(!loading){ loading=new Promise((res,rej)=>{ const s=document.createElement('script'); s.src=CDN; s.onload=res; s.onerror=()=>rej(new Error('three')); document.head.appendChild(s); }).catch(e=>{ loading=null; throw e; }); } return loading; }
  function texturaCancha(){ const c=document.createElement('canvas'); c.width=1024; c.height=1536; const g=c.getContext('2d');
    for(let i=0;i<12;i++){ g.fillStyle=i%2?'#0f5a3c':'#0c4f34'; g.fillRect(0,i*128,1024,128); }
    g.strokeStyle='rgba(255,255,255,.78)'; g.lineWidth=6; g.strokeRect(40,40,944,1456); g.beginPath(); g.moveTo(40,768); g.lineTo(984,768); g.stroke();
    g.beginPath(); g.arc(512,768,120,0,Math.PI*2); g.stroke(); g.beginPath(); g.arc(512,768,6,0,Math.PI*2); g.fillStyle='rgba(255,255,255,.8)'; g.fill();
    g.strokeRect(232,40,560,230); g.strokeRect(232,1266,560,230); g.strokeRect(372,40,280,90); g.strokeRect(372,1406,280,90);
    const t=new THREE.CanvasTexture(c); t.anisotropy=4; return t; }
  function texturaBalon(){ const c=document.createElement('canvas'); c.width=512; c.height=256; const g=c.getContext('2d'); g.fillStyle='#f4f1e6'; g.fillRect(0,0,512,256);
    g.fillStyle='#1b1b1b'; for(let i=0;i<8;i++){ for(let j=0;j<4;j++){ const x=i*64+(j%2?32:0), y=j*64+32; g.beginPath(); for(let k=0;k<5;k++){ const a=k*2*Math.PI/5-Math.PI/2; g[k?'lineTo':'moveTo'](x+Math.cos(a)*18,y+Math.sin(a)*18); } g.closePath(); g.fill(); } }
    return new THREE.CanvasTexture(c); }
  function crear(el,opts){
    opts=opts||{}; const W=el.clientWidth||600, H=el.clientHeight||300;
    const renderer=new THREE.WebGLRenderer({antialias:true,alpha:true,powerPreference:'low-power'}); renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,1.25)); renderer.setSize(W,H); renderer.domElement.style.cssText='position:absolute;inset:0;width:100%;height:100%;display:block'; el.appendChild(renderer.domElement);
    const scene=new THREE.Scene(); scene.fog=new THREE.Fog(0x072a1e,14,60);
    const cam=new THREE.PerspectiveCamera(opts.fov||42,W/H,.1,120); cam.position.set(0,opts.alto||5.5,opts.lejos||16); cam.lookAt(0,0,-2);
    const cancha=new THREE.Mesh(new THREE.PlaneGeometry(26,40),new THREE.MeshStandardMaterial({map:texturaCancha(),roughness:.95,metalness:0})); cancha.rotation.x=-Math.PI/2; cancha.position.z=-8; scene.add(cancha);
    scene.add(new THREE.AmbientLight(0xbfe3cf,.55));
    const l1=new THREE.SpotLight(0xffe08a,1.6,80,Math.PI/5,.6,1); l1.position.set(-14,18,2); l1.target.position.set(-2,0,-6); scene.add(l1,l1.target);
    const l2=new THREE.SpotLight(0xfff2c0,1.3,80,Math.PI/5,.6,1); l2.position.set(14,18,2); l2.target.position.set(2,0,-6); scene.add(l2,l2.target);
    const balon=new THREE.Mesh(new THREE.SphereGeometry(.75,32,32),new THREE.MeshStandardMaterial({map:texturaBalon(),roughness:.55,metalness:.05})); balon.position.set(opts.balonX==null?3.2:opts.balonX,1.6,2); scene.add(balon);
    const lb=new THREE.PointLight(0xfff4d0,.9,12); lb.position.set(balon.position.x+2,4,balon.position.z+3); scene.add(lb);
    const halo=new THREE.Mesh(new THREE.CircleGeometry(1.1,32),new THREE.MeshBasicMaterial({color:0x000000,transparent:true,opacity:.28})); halo.rotation.x=-Math.PI/2; halo.position.set(balon.position.x,.02,balon.position.z); scene.add(halo);
    const postes=new THREE.Group(); const matP=new THREE.MeshStandardMaterial({color:0xf3f0e6,roughness:.4}); const geoV=new THREE.CylinderGeometry(.07,.07,2.4,10), geoH=new THREE.CylinderGeometry(.07,.07,7.3,10);
    [[-3.6,1.2,-27.6],[3.6,1.2,-27.6]].forEach(p=>{ const m=new THREE.Mesh(geoV,matP); m.position.set(...p); postes.add(m); }); const tr=new THREE.Mesh(geoH,matP); tr.rotation.z=Math.PI/2; tr.position.set(0,2.4,-27.6); postes.add(tr); scene.add(postes);
    let t=0, mx=0,my=0, tx=0,ty=0, raf=0, vivo=true;
    const onMove=e=>{ const r=el.getBoundingClientRect(); const x=(e.touches?e.touches[0].clientX:e.clientX), y=(e.touches?e.touches[0].clientY:e.clientY); tx=((x-r.left)/r.width-.5)*2; ty=((y-r.top)/r.height-.5)*2; };
    const onOri=e=>{ if(e.gamma==null) return; tx=Math.max(-1,Math.min(1,e.gamma/30)); ty=Math.max(-1,Math.min(1,(e.beta-45)/40)); };
    if(!reduce()){ el.addEventListener('mousemove',onMove,{passive:true}); window.addEventListener('deviceorientation',onOri,{passive:true}); }
    function frame(){ if(!vivo) return; if(document.hidden){ raf=requestAnimationFrame(frame); return; } t+=.008; mx+=(tx-mx)*.05; my+=(ty-my)*.05;
      cam.position.x=Math.sin(t*.6)*1.2+mx*1.4; cam.position.y=(opts.alto||5.5)+my*.6; cam.lookAt(mx*1.5,.6,-4);
      balon.rotation.y+=.01; balon.rotation.x+=.004; balon.position.y=1.6+Math.sin(t*1.8)*.25; halo.scale.setScalar(1+Math.sin(t*1.8)*.08);
      renderer.render(scene,cam); if(!reduce()) raf=requestAnimationFrame(frame); }
    frame(); if(reduce()) renderer.render(scene,cam);
    const onResize=()=>{ const w=el.clientWidth||W, h=el.clientHeight||H; renderer.setSize(w,h); cam.aspect=w/h; cam.updateProjectionMatrix(); if(reduce()) renderer.render(scene,cam); };
    window.addEventListener('resize',onResize);
    const inst={ destruir(){ vivo=false; cancelAnimationFrame(raf); window.removeEventListener('resize',onResize); el.removeEventListener('mousemove',onMove); window.removeEventListener('deviceorientation',onOri); renderer.dispose(); scene.traverse(o=>{ if(o.geometry) o.geometry.dispose(); if(o.material){ if(o.material.map) o.material.map.dispose(); o.material.dispose(); } }); if(renderer.domElement.parentNode) renderer.domElement.parentNode.removeChild(renderer.domElement); } };
    return inst;
  }

  /* ---------- Escenas por módulo: un objeto 3D propio de cada sección, a la derecha del título ---------- */
  function lienzo(w,h,pintar){ const c=document.createElement('canvas'); c.width=w; c.height=h; pintar(c.getContext('2d'),w,h); const t=new THREE.CanvasTexture(c); t.anisotropy=4; return t; }
  const ORO=()=>new THREE.MeshStandardMaterial({color:0xf5c842,metalness:.55,roughness:.28,emissive:0x3a2a00,emissiveIntensity:.35});
  const VERDE=()=>new THREE.MeshStandardMaterial({color:0x1d6b4a,metalness:.15,roughness:.45});
  function tarjeta(ancho,alto,tex,grosor){ const g=new THREE.BoxGeometry(ancho,alto,grosor||.04); const borde=new THREE.MeshStandardMaterial({color:0xe9e4d4,roughness:.6}); const cara=new THREE.MeshStandardMaterial({map:tex,roughness:.55}); return new THREE.Mesh(g,[borde,borde,borde,borde,cara,cara]); }
  const ESCENAS={
    tesoreria(g,o){ const an=[];
      [[-1.3,9,0],[0,14,.0],[1.3,6,0]].forEach(([x,n],k)=>{ for(let i=0;i<n;i++){ const m=new THREE.Mesh(new THREE.CylinderGeometry(.55,.55,.13,40),ORO()); m.position.set(x+(Math.random()-.5)*.05,-1.2+i*.14,-.4+k*.35); g.add(m); if(i===n-1) an.push(m); } });
      const tex=lienzo(1024,440,(c,w,h)=>{ c.fillStyle='#f6f1dc'; c.fillRect(0,0,w,h); c.fillStyle='#0b3324'; c.fillRect(0,0,w,70); c.fillStyle='#f5d34b'; c.font='bold 40px Arial'; c.fillText('LMSFV · CHEQUE',28,50); c.fillStyle='#0b3324'; c.font='bold 34px Arial'; c.fillText('No. 001501',760,120); c.font='28px Arial'; c.fillText('Páguese a la orden de',28,170); c.fillRect(28,215,690,3); c.fillText('La cantidad de',28,270); c.fillRect(28,315,690,3); c.strokeStyle='#0b3324'; c.lineWidth=4; c.strokeRect(760,160,230,70); c.font='bold 34px Arial'; c.fillText('L ****.**',780,208); c.fillRect(640,395,340,3); c.font='22px Arial'; c.fillText('Firma',780,425); });
      const ch=tarjeta(3.3,1.42,tex,.02); ch.position.set(.1,1.25,.9); ch.rotation.set(-.35,-.35,.08); g.add(ch);
      return t=>{ ch.position.y=1.25+Math.sin(t*1.6)*.12; ch.rotation.z=.08+Math.sin(t*1.1)*.05; an.forEach((m,i)=>{ m.rotation.y=t*(1.2+i*.3); }); }; },
    secretaria(g){ const cs=[]; const col=['#f5d34b','#ffffff','#8fd3ff'];
      for(let k=0;k<3;k++){ const tex=lienzo(512,720,(c,w,h)=>{ c.fillStyle='#f3f0e6'; c.fillRect(0,0,w,h); c.fillStyle='#0b3324'; c.fillRect(0,0,w,150); c.fillStyle='#f5d34b'; c.font='bold 52px Arial'; c.fillText('LMSFV',30,70); c.fillStyle='#e6f1ea'; c.font='30px Arial'; c.fillText('Carnet de jugador',30,120); c.fillStyle=col[k]; c.fillRect(150,190,212,250); c.fillStyle='#0b3324'; c.beginPath(); c.arc(256,290,55,0,Math.PI*2); c.fill(); c.fillRect(176,360,160,80); c.fillStyle='#0b3324'; for(let i=0;i<4;i++) c.fillRect(40,480+i*50,i%2?300:420,16); });
        const m=tarjeta(1.45,2.05,tex); m.position.set((k-1)*1.15,.2,k*.25); m.rotation.set(-.12,-.4+k*.25,(k-1)*-.18); g.add(m); cs.push(m); }
      return t=>cs.forEach((m,k)=>{ m.position.y=.2+Math.sin(t*1.5+k)*.14; }); },
    competencia(g){ const oro=ORO(); const pts=[]; for(let i=0;i<=12;i++){ const y=i/12; pts.push(new THREE.Vector2(.25+Math.pow(y,1.6)*.95,y*1.5)); }
      const copa=new THREE.Mesh(new THREE.LatheGeometry(pts,40),oro); copa.material.side=THREE.DoubleSide; copa.position.y=.15; g.add(copa);
      [[-1,1],[1,1]].forEach(([s])=>{ const asa=new THREE.Mesh(new THREE.TorusGeometry(.38,.07,12,30,Math.PI*1.2),oro); asa.position.set(s*1.05,1.05,0); asa.rotation.z=s>0?-Math.PI*.6:Math.PI*.6+Math.PI*.2; g.add(asa); });
      const tallo=new THREE.Mesh(new THREE.CylinderGeometry(.12,.2,.75,20),oro); tallo.position.y=-.2; g.add(tallo);
      const base=new THREE.Mesh(new THREE.BoxGeometry(1.3,.45,1.3),VERDE()); base.position.y=-.8; g.add(base); const placa=new THREE.Mesh(new THREE.BoxGeometry(.8,.16,.02),oro); placa.position.set(0,-.8,.66); g.add(placa);
      const balon=new THREE.Mesh(new THREE.SphereGeometry(.42,32,32),new THREE.MeshStandardMaterial({map:texturaBalon(),roughness:.55})); g.add(balon);
      return t=>{ copa.rotation.y=t*.5; balon.position.set(Math.cos(t*1.1)*2,0.3+Math.sin(t*2.2)*.25,Math.sin(t*1.1)*1.2); balon.rotation.x+=.03; balon.rotation.y+=.02; }; },
    disciplina(g){ const mk=(color,x,z)=>{ const m=new THREE.Mesh(new THREE.BoxGeometry(1.2,1.7,.05),new THREE.MeshStandardMaterial({color,roughness:.35,metalness:.05})); m.position.set(x,.2,z); g.add(m); return m; };
      const am=mk(0xf5d34b,-.75,0), ro=mk(0xe63946,.75,.4);
      const silbato=new THREE.Group(); const sm=new THREE.MeshStandardMaterial({color:0xd8dde3,metalness:.7,roughness:.25}); const cuerpo=new THREE.Mesh(new THREE.CylinderGeometry(.3,.3,.5,28),sm); cuerpo.rotation.x=Math.PI/2; const boca=new THREE.Mesh(new THREE.BoxGeometry(.5,.16,.22),sm); boca.position.set(.4,.12,0); silbato.add(cuerpo,boca); silbato.position.set(0,-1.15,.8); g.add(silbato);
      return t=>{ am.rotation.y=Math.sin(t*1.2)*.6-.25; ro.rotation.y=Math.sin(t*1.2+1.4)*.6+.25; am.position.y=.2+Math.sin(t*1.6)*.12; ro.position.y=.2+Math.cos(t*1.6)*.12; silbato.rotation.y=t*.8; }; },
    reportes(g){ const bars=[]; const alto=[1.1,1.7,1.35,2.3,1.9,2.8];
      const piso=new THREE.Mesh(new THREE.BoxGeometry(4.4,.08,2),VERDE()); piso.position.y=-1.25; g.add(piso);
      alto.forEach((h,i)=>{ const m=new THREE.Mesh(new THREE.BoxGeometry(.5,1,.5),i===alto.length-1?ORO():new THREE.MeshStandardMaterial({color:i%2?0x2f8f64:0x3fae7b,roughness:.4})); m.position.set(-1.75+i*.7,0,0); m.userData.h=h; g.add(m); bars.push(m); });
      const curva=new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(alto.map((h,i)=>new THREE.Vector3(-1.75+i*.7,-1.2+h+.25,.4))),60,.035,8),new THREE.MeshStandardMaterial({color:0xffe27a,emissive:0x5a4300,emissiveIntensity:.6})); g.add(curva);
      return t=>bars.forEach((m,i)=>{ const k=Math.min(1,Math.max(0,(t*1.2-i*.12))); const e=1-Math.pow(1-k,3); const h=Math.max(.02,m.userData.h*e*(1+Math.sin(t*1.3+i)*.03)); m.scale.y=h; m.position.y=-1.21+h/2; }); },
    auditoria(g){ const sh=new THREE.Shape(); sh.moveTo(0,1.3); sh.quadraticCurveTo(.7,1.15,1.05,1.1); sh.quadraticCurveTo(1.05,-.4,0,-1.25); sh.quadraticCurveTo(-1.05,-.4,-1.05,1.1); sh.quadraticCurveTo(-.7,1.15,0,1.3);
      const esc=new THREE.Mesh(new THREE.ExtrudeGeometry(sh,{depth:.25,bevelEnabled:true,bevelThickness:.08,bevelSize:.07,bevelSegments:3}),[VERDE(),ORO()]); esc.position.z=-.1; g.add(esc);
      const ck=new THREE.Shape(); ck.moveTo(-.45,.05); ck.lineTo(-.15,-.3); ck.lineTo(.5,.45); ck.lineTo(.38,.56); ck.lineTo(-.15,-.06); ck.lineTo(-.33,.17); ck.lineTo(-.45,.05);
      const chk=new THREE.Mesh(new THREE.ExtrudeGeometry(ck,{depth:.12,bevelEnabled:false}),ORO()); chk.position.z=.32; g.add(chk);
      const lupa=new THREE.Group(); const aro=new THREE.Mesh(new THREE.TorusGeometry(.45,.07,14,40),new THREE.MeshStandardMaterial({color:0xe9e4d4,metalness:.6,roughness:.3})); const vidrio=new THREE.Mesh(new THREE.CircleGeometry(.43,32),new THREE.MeshStandardMaterial({color:0x8fd3ff,transparent:true,opacity:.25,roughness:.05})); const mango=new THREE.Mesh(new THREE.CylinderGeometry(.07,.09,.8,14),new THREE.MeshStandardMaterial({color:0x3a2a12,roughness:.6})); mango.position.set(.55,-.55,0); mango.rotation.z=Math.PI/4; lupa.add(aro,vidrio,mango); g.add(lupa);
      return t=>{ esc.rotation.y=Math.sin(t*.7)*.35; chk.rotation.y=esc.rotation.y; lupa.position.set(Math.cos(t*.9)*1.6,Math.sin(t*1.3)*.6+.2,1); lupa.rotation.z=Math.sin(t)*.2; }; },
    config(g){ const rueda=(r,n,c)=>{ const s=new THREE.Shape(); for(let i=0;i<n*2;i++){ const a=i/(n*2)*Math.PI*2, rr=i%2?r:r*1.18, a2=(i+1)/(n*2)*Math.PI*2; if(!i) s.moveTo(Math.cos(a)*rr,Math.sin(a)*rr); s.lineTo(Math.cos(a)*rr,Math.sin(a)*rr); s.lineTo(Math.cos(a2)*rr,Math.sin(a2)*rr); } const h=new THREE.Path(); h.absarc(0,0,r*.38,0,Math.PI*2,true); s.holes.push(h); return new THREE.Mesh(new THREE.ExtrudeGeometry(s,{depth:.3,bevelEnabled:true,bevelThickness:.04,bevelSize:.03,bevelSegments:2}),c); };
      const a=rueda(1,12,ORO()), b=rueda(.62,8,VERDE()); a.position.set(-.5,.1,0); b.position.set(1.05,-.75,.2); g.add(a,b);
      return t=>{ a.rotation.z=t*.6; b.rotation.z=-t*.6*12/8+.2; }; }
  };
  ESCENAS.miequipo=ESCENAS.competencia;
  function crearModulo(el,opts){
    const W=el.clientWidth||600, H=el.clientHeight||200;
    const renderer=new THREE.WebGLRenderer({antialias:true,alpha:true,powerPreference:'low-power'}); renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,1.5)); renderer.setSize(W,H); renderer.domElement.style.cssText='position:absolute;inset:0;width:100%;height:100%;display:block'; el.appendChild(renderer.domElement);
    const scene=new THREE.Scene(); const cam=new THREE.PerspectiveCamera(36,W/H,.1,60); cam.position.set(0,.6,9); cam.lookAt(0,0,0);
    scene.add(new THREE.AmbientLight(0xcfe9da,.55)); const k1=new THREE.PointLight(0xffe7a0,1.25,40); k1.position.set(5,6,7); const k2=new THREE.PointLight(0x8fe0b8,.7,40); k2.position.set(-6,2,5); const k3=new THREE.DirectionalLight(0xffffff,.45); k3.position.set(0,8,3); scene.add(k1,k2,k3);
    const g=new THREE.Group(); scene.add(g); const anim=ESCENAS[opts.escena](g,opts)||(()=>{});
    const sombra=new THREE.Mesh(new THREE.CircleGeometry(1.9,40),new THREE.MeshBasicMaterial({color:0x000000,transparent:true,opacity:.22})); sombra.rotation.x=-Math.PI/2; sombra.position.y=-1.45; g.add(sombra);
    const ubicar=()=>{ const a=(el.clientWidth||W)/(el.clientHeight||H); const x=Math.max(1.6,Math.min(5.2,a*1.55)); g.position.set(x,a<1.6?-.15:0,0); const sc=a<1.6?.62:(a<2.4?.8:1); g.scale.setScalar(sc); };
    ubicar();
    let t=0,mx=0,my=0,tx=0,ty=0,raf=0,vivo=true;
    const onMove=e=>{ const r=el.getBoundingClientRect(); tx=((e.clientX-r.left)/r.width-.5)*2; ty=((e.clientY-r.top)/r.height-.5)*2; };
    const onOri=e=>{ if(e.gamma==null) return; tx=Math.max(-1,Math.min(1,e.gamma/30)); ty=Math.max(-1,Math.min(1,(e.beta-45)/40)); };
    if(!reduce()){ el.addEventListener('mousemove',onMove,{passive:true}); window.addEventListener('deviceorientation',onOri,{passive:true}); }
    function frame(){ if(!vivo) return; if(document.hidden){ raf=requestAnimationFrame(frame); return; } t+=.016; mx+=(tx-mx)*.06; my+=(ty-my)*.06;
      g.rotation.y=-.35+mx*.45+Math.sin(t*.4)*.08; g.rotation.x=.12+my*.18; anim(t); renderer.render(scene,cam); if(!reduce()) raf=requestAnimationFrame(frame); }
    if(reduce()){ anim(3); renderer.render(scene,cam); } else frame();
    const onResize=()=>{ const w=el.clientWidth||W, h=el.clientHeight||H; renderer.setSize(w,h); cam.aspect=w/h; cam.updateProjectionMatrix(); ubicar(); if(reduce()) renderer.render(scene,cam); };
    window.addEventListener('resize',onResize);
    return { destruir(){ vivo=false; cancelAnimationFrame(raf); window.removeEventListener('resize',onResize); el.removeEventListener('mousemove',onMove); window.removeEventListener('deviceorientation',onOri); renderer.dispose(); scene.traverse(o=>{ if(o.geometry) o.geometry.dispose(); const ms=o.material?(Array.isArray(o.material)?o.material:[o.material]):[]; ms.forEach(m=>{ if(m.map) m.map.dispose(); m.dispose(); }); }); if(renderer.domElement.parentNode) renderer.domElement.parentNode.removeChild(renderer.domElement); } };
  }
  window.Escena3D={
    async montar(el,opts){ if(!el) return null; this.desmontar(el); try{ await cargar(); }catch(e){ el.classList.add('sin3d'); return null; } if(!el.isConnected) return null; try{ const i=(opts&&opts.escena&&ESCENAS[opts.escena])?crearModulo(el,opts):crear(el,opts); activas.set(el,i); el.classList.add('con3d'); return i; }catch(e){ console.warn('3D',e); el.classList.add('sin3d'); return null; } },
    desmontar(el){ const i=activas.get(el); if(i){ i.destruir(); activas.delete(el); } },
    limpiar(){ for(const [el,i] of activas){ if(!el.isConnected){ i.destruir(); activas.delete(el); } } }
  };
})();
