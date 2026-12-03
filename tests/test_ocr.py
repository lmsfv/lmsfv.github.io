from playwright.sync_api import sync_playwright
errs=[]; U='file:///home/claude/work/lmsfv-gestion/web/index.html'
BOLETA="""BANCO ATLANTIDA S.A.
COMPROBANTE DE DEPOSITO
Agencia: Circunvalacion   Fecha: 03/12/2026 10:42
Cuenta No. 01-001-00123456  LIGA MAYOR SAMPEDRANA
Efectivo        L 2,590.00
Total           L 2,590.00
No. de boleta 778899   Cajero 12"""
BAC="""BAC Credomatic
Transferencia a terceros exitosa
Fecha 02/12/2026
Monto L 1,450.00
Cuenta destino ****3456 LIGA MAYOR SAMPEDRANA DE FUTBOL
Numero de referencia 20261202334455
Concepto: jornada 5"""
FOSFOROS="""FOSFOROS EL SOL
40 unidades
Hecho en Honduras
Mantener lejos del alcance de los ninos"""
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']); c=b.new_context(viewport={'width':390,'height':844},is_mobile=True); pg=c.new_page()
    pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(300); pg.evaluate("localStorage.clear()"); pg.goto(U+'#config'); pg.wait_for_timeout(300)
    pg.fill('#fEqImport textarea','Independiente; ; '); pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(300)
    ind=pg.evaluate("Object.keys(S.equipos)[0]")
    for name,txt in [('BOLETA',BOLETA),('BAC',BAC),('FOSFOROS',FOSFOROS)]:
        print(name, pg.evaluate("t=>{const r=OCR.analizar(t); delete r.texto; return r;}",txt))
    db=pg.evaluate("localStorage.getItem('lmsfv_db')")
    pg.goto(U+'?rol=delegado&equipo='+ind+'#pago'); pg.wait_for_timeout(300); pg.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db); pg.reload(); pg.wait_for_timeout(500)
    # fósforos: bloqueado
    pg.evaluate("t=>{ window.__ocrMock=async()=>t; }",FOSFOROS)
    pg.set_input_files('#fPago input[name=foto]','/tmp/boleta.jpg'); pg.wait_for_timeout(800); print('OCRBOX fosforos:',pg.locator('#ocrBox').inner_text()[:120])
    pg.fill('#fPago input[name=monto]','100'); pg.fill('#fPago input[name=ref]','111222'); pg.click('#btnEnviar'); pg.wait_for_timeout(400); print('TOAST 1:',pg.locator('.toast').all_inner_texts())
    pg.click('#btnEnviar'); pg.wait_for_timeout(600); print('2o intento bloqueado:',pg.evaluate("location.hash"), pg.evaluate("Object.keys(S.pagos).length"))
    # boleta real: prellena
    pg.reload(); pg.wait_for_timeout(500); pg.evaluate("t=>{ window.__ocrMock=async()=>t; }",BOLETA)
    pg.set_input_files('#fPago input[name=foto]','/tmp/boleta.jpg'); pg.wait_for_timeout(800); print('OCRBOX boleta:',pg.locator('#ocrBox').inner_text()[:160])
    print('PRELLENO:',pg.evaluate("[document.querySelector('#fPago [name=monto]').value, document.querySelector('#fPago [name=ref]').value, document.querySelector('#fPago [name=fecha]').value, document.querySelector('#fPago [name=banco]').value]"))
    pg.fill('#fPago input[name=monto]','2000'); pg.click('#btnEnviar'); pg.wait_for_timeout(400); print('TOAST monto:',pg.locator('.toast').all_inner_texts())
    pg.fill('#fPago input[name=monto]','2590'); pg.click('#btnEnviar'); pg.wait_for_timeout(900); print('TOASTS fin:',pg.locator('.toast').all_inner_texts()); print('ENVIADO:',pg.evaluate("Object.values(S.pagos).map(p=>[p.verificacion,p.ocr&&p.ocr.ref,p.monto])"))
    b.close()
print('ERRORS:',errs)
