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
  window.Escena3D={
    async montar(el,opts){ if(!el) return null; this.desmontar(el); try{ await cargar(); }catch(e){ el.classList.add('sin3d'); return null; } if(!el.isConnected) return null; try{ const i=crear(el,opts); activas.set(el,i); el.classList.add('con3d'); return i; }catch(e){ console.warn('3D',e); el.classList.add('sin3d'); return null; } },
    desmontar(el){ const i=activas.get(el); if(i){ i.destruir(); activas.delete(el); } },
    limpiar(){ for(const [el,i] of activas){ if(!el.isConnected){ i.destruir(); activas.delete(el); } } }
  };
})();
