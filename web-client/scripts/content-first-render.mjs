// Use a previously reviewed local Playwright installation; never download browsers here.
import {pathToFileURL,fileURLToPath} from 'node:url';
import {isAbsolute} from 'node:path';
if(!process.env.PLAYWRIGHT_MODULE||!isAbsolute(process.env.PLAYWRIGHT_MODULE)||!process.env.EVIDENCE||!isAbsolute(process.env.EVIDENCE))throw Error('Set absolute PLAYWRIGHT_MODULE and fresh EVIDENCE directory paths');
const {chromium,firefox,webkit}=await import(pathToFileURL(process.env.PLAYWRIGHT_MODULE).href);
import {readFile,writeFile,mkdir,readdir} from 'node:fs/promises';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
const dist=fileURLToPath(new URL('../dist',import.meta.url)),out=resolve(process.env.EVIDENCE);await mkdir(out,{mode:0o700});
const origin='https://calendar-fixture.invalid';
const assets=new Map([['/',{body:await readFile(dist+'/index.html'),contentType:'text/html'}]]);
for(const f of await readdir(dist+'/assets'))assets.set('/assets/'+f,{body:await readFile(dist+'/assets/'+f),contentType:f.endsWith('.js')?'application/javascript':'text/css'});
const xml=(body)=>'<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'+body+'</d:multistatus>';
const response=(href,props)=>'<d:response><d:href>'+href+'</d:href><d:propstat><d:prop>'+props+'</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
const collection='/dav/fixture/garden/';
const fixtureEvents=[['Garden planning','20261210T100000Z','20261210T110000Z'],['Reading hour','20261210T113000Z','20261210T114500Z'],['Seed inventory','20261210T120000Z','20261210T123000Z'],['Water plants','20261210T140000Z','20261210T143000Z'],['Weekend notes','20261212T100000Z','20261212T110000Z']];
const report=xml(fixtureEvents.map(([name,start,end],i)=>response(collection+'event-'+i+'.ics','<d:getetag>"sample-'+i+'"</d:getetag><c:calendar-data>'+['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//Fixture//EN','BEGIN:VEVENT','UID:sample-'+i,'DTSTAMP:20261210T000000Z','DTSTART:'+start,'DTEND:'+end,'SUMMARY:'+name,'END:VEVENT','END:VCALENDAR'].join('\r\n')+'</c:calendar-data>')).join(''));
const engines={chromium,firefox,webkit};
const engine=process.env.ENGINE||'chromium';
const browser=await engines[engine].launch({headless:true,executablePath:process.env.ENGINE_BIN||undefined});
const results=[];
try {
 for(const width of [390,1440])for(const colorScheme of ['light','dark']){
  const context=await browser.newContext({viewport:{width,height:900},colorScheme,timezoneId:'UTC',locale:'en-US',serviceWorkers:'block'});
  const page=await context.newPage();const unexpected=[],errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await context.route('**/*',async route=>{
    const req=route.request(),u=new URL(req.url());
    if(u.origin!==origin){unexpected.push('external');return route.abort();}
    if(req.method()==='GET'&&assets.has(u.pathname))return route.fulfill({status:200,...assets.get(u.pathname)});
    let body;
    if(req.method()==='PROPFIND'&&u.pathname==='/dav/')body=xml(response('/dav/','<c:calendar-home-set><d:href>/dav/fixture/</d:href></c:calendar-home-set>'));
    if(req.method()==='PROPFIND'&&u.pathname==='/dav/fixture/')body=xml(response(collection,'<d:resourcetype><c:calendar/></d:resourcetype><d:displayname>Sample garden</d:displayname><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set>'));
    if(req.method()==='REPORT'&&u.pathname===collection)body=report;
    if(body)return route.fulfill({status:207,contentType:'application/xml',body});
    unexpected.push(req.method()+' '+u.pathname);return route.abort();
  });
  await page.clock.install({time:new Date('2026-12-10T08:00:00Z')});
  await page.goto(origin+'/');
  await page.getByLabel('Username').fill('fixture-user');await page.getByLabel('Password',{exact:true}).fill('synthetic-password');
  await page.getByRole('button',{name:'Sign in',exact:true}).click();
  await page.locator('.board').waitFor();
  await page.locator('.events .event').first().waitFor();
  const capture=async state=>{
    const metrics=await page.evaluate(()=>({viewport:innerWidth,documentWidth:document.documentElement.scrollWidth,panels:[...document.querySelectorAll('.layout .panel')].map(e=>({radius:getComputedStyle(e).borderTopLeftRadius,border:getComputedStyle(e).borderTopWidth})),targets:[...document.querySelectorAll('.board-bar,.time-block,.events .event')].map(e=>({kind:e.classList.contains('board-bar')?'month':e.classList.contains('time-block')?'time':'agenda',height:Math.round(e.getBoundingClientRect().height)}))}));
    results.push({engine,width,colorScheme,state,...metrics});
    await page.screenshot({path:out+'/'+engine+'-'+width+'-'+colorScheme+'-'+state+'.png',fullPage:true});
  };
  await capture('month');
  await page.locator('.toolbar select').first().selectOption('Agenda');await capture('agenda');
  await page.locator('.events .event').filter({hasText:'Garden planning'}).click();await page.getByRole('dialog').waitFor();await capture('details');await page.getByRole('button',{name:'Close',exact:true}).click();
  await page.getByLabel('Search events').fill('no matching synthetic event');await page.getByText('No events to display.').waitFor();await capture('empty');await page.getByLabel('Search events').fill('');
  await page.locator('.toolbar select').first().selectOption('Week');await page.locator('.timeline').first().waitFor();await capture('week');
  assert.deepEqual(errors,[]);assert.deepEqual(unexpected,[]);
  await context.close();
 }
 assert.equal(results.length,20);
 for(const x of results){assert.ok(x.documentWidth<=x.width+1,'Page overflow: '+x.state);assert.ok(x.panels.every(p=>p.radius==='0px'),'Enclosing panel radius');assert.ok(x.targets.filter(t=>t.kind==='agenda').every(t=>t.height>=44),'Agenda target height');}
 await writeFile(out+'/'+engine+'.json',JSON.stringify(results,null,2),{flag:'wx',mode:0o600});console.log(engine+': '+results.length+' captures; no page errors or unmatched requests');
}finally{await browser.close();}
