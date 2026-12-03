from playwright.sync_api import sync_playwright
import datetime
errs=[]; U='file:///home/claude/work/lmsfv-gestion/web/index.html'
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']); c=b.new_context(viewport={'width':1400,'height':900}); pg=c.new_page()
    pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(300); pg.evaluate("localStorage.clear()"); pg.goto(U+'#config'); pg.wait_for_timeout(300)
    pg.fill('#fEqImport textarea','Independiente; ; \nBayer FC; ; \nC.D. City; ; \nPlatense; ; '); pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(400)
    ids=pg.evaluate("Object.fromEntries(Object.entries(S.equipos).map(([i,e])=>[e.nombre,i]))"); ind=ids['Independiente']; bay=ids['Bayer FC']; city=ids['C.D. City']; pla=ids['Platense']
    today=datetime.date.today(); d1=today.isoformat(); d2=(today+datetime.timedelta(days=7)).isoformat()
    for (j,f,l,v) in [(1,d1,ind,bay),(1,d1,city,pla),(2,d2,ind,city)]:
        pg.goto(U+'#competencia'); pg.wait_for_timeout(300); pg.click('button[data-act="p-new"]'); pg.wait_for_timeout(200)
        pg.select_option('#modalForm select[name=localId]',l); pg.select_option('#modalForm select[name=visitaId]',v); pg.fill('#modalForm input[name=jornada]',str(j)); pg.fill('#modalForm input[name=fecha]',f); pg.click('#mOk'); pg.wait_for_timeout(400)
    pg.goto(U+'#tesoreria'); pg.wait_for_timeout(300); pg.click('button[data-tab="tesoreria:cargos"]'); pg.wait_for_timeout(300)
    print('GEN btn:',pg.locator('button[data-act="gen-jornadas"]').inner_text()); pg.click('button[data-act="gen-jornadas"]'); pg.wait_for_timeout(300); pg.click('#mOk'); pg.wait_for_timeout(1200)
    print('GEN btn2:',pg.locator('button[data-act="gen-jornadas"]').inner_text(), '| movs:',pg.evaluate("movArr().length"))
    pg.click('button[data-tab="tesoreria:estado"]'); pg.wait_for_timeout(300)
    print('RESUMEN:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t][0][:200])
    pg.goto(U+'#tablero'); pg.wait_for_timeout(300); print('TABLERO antes:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t or 'Platense' in t])
    # activar jornada 1
    pg.goto(U+'#competencia'); pg.wait_for_timeout(300); pg.fill('#fJornada input[name=numero]','1'); pg.fill('#fJornada input[name=fecha]',d1); pg.fill('#fJornada input[name=corte]','23:59'); pg.click('#fJornada button[type=submit]'); pg.wait_for_timeout(400)
    pg.goto(U+'#tablero'); pg.wait_for_timeout(300); print('TABLERO J1 activa:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t or 'Platense' in t])
    print('IND saldo/porVencer:',pg.evaluate("[saldo(arguments0), porVencer(arguments0)]".replace('arguments0',repr(ind))))
    # reprogramar partido J2 → J3, cargo se mueve
    pg.goto(U+'#competencia'); pg.wait_for_timeout(300); pg.select_option('select[data-jsel]','2'); pg.wait_for_timeout(300)
    pg.locator('button[data-act="p-edit"]').first.click(); pg.wait_for_timeout(200); pg.fill('#modalForm input[name=jornada]','3'); pg.click('#mOk'); pg.wait_for_timeout(600)
    print('CARGOS J3:',pg.evaluate("movArr().filter(m=>m.venceJornada===3).map(m=>m.concepto.slice(0,30))"))
    # sanción vitalicia a un delegado
    pg.goto(U+'#disciplina'); pg.wait_for_timeout(300); pg.click('button[data-tab="disciplina:nueva"]'); pg.wait_for_timeout(300)
    pg.select_option('#sAplica','delegado'); pg.wait_for_timeout(200); pg.fill('#fSanc input[name=persona]','Fulano De Tal'); pg.select_option('#fSanc select[name=equipoId]',bay); pg.select_option('#sCat','res.vitalicia'); pg.wait_for_timeout(100)
    print('PREVIEW:',pg.locator('#sPreview').inner_text()[:160]); pg.fill('#fSanc input[name=detalle]','Asamblea 2026, acta 12'); pg.click('#fSanc button[type=submit]'); pg.wait_for_timeout(500)
    print('VIGENTES:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Fulano' in t])
    pg.goto(U+'#tablero'); pg.wait_for_timeout(300); print('TABLERO sanc:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Fulano' in t])
    db=pg.evaluate("localStorage.getItem('lmsfv_db')")
    m=b.new_context(viewport={'width':390,'height':844},is_mobile=True); d=m.new_page(); d.on('pageerror',lambda e: errs.append(str(e)))
    d.goto(U+'?rol=delegado&equipo='+ind+'#inicio'); d.wait_for_timeout(300); d.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db); d.reload(); d.wait_for_timeout(800)
    t=d.locator('main').inner_text().replace('\n',' | '); print('PORTAL:',t[t.find('Tu equipo'):t.find('Tu equipo')+200]); print('PORTAL sanc:',t[t.find('Sancionados'):t.find('Sancionados')+220])
    b.close()
print('ERRORS:',errs)
