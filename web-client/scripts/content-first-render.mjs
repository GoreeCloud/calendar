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
const makeReport=events=>xml(events.map(([name,start,end],i)=>response(collection+'event-'+i+'.ics','<d:getetag>"sample-'+i+'"</d:getetag><c:calendar-data>'+['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//Fixture//EN','BEGIN:VEVENT','UID:sample-'+i,'DTSTAMP:20261210T000000Z',(start.length===8?'DTSTART;VALUE=DATE:':'DTSTART:')+start,(end.length===8?'DTEND;VALUE=DATE:':'DTEND:')+end,'SUMMARY:'+name,'END:VEVENT','END:VCALENDAR'].join('\r\n')+'</c:calendar-data>')).join(''));
const report=makeReport(fixtureEvents);
const denseReport=makeReport([...fixtureEvents,...Array.from({length:10},(_,i)=>['Overlap '+(i+1),'20261210T130000Z','20261210T140000Z']),...Array.from({length:5},(_,i)=>['All day '+(i+1),'20261210','20261211'])]);
const engines={chromium,firefox,webkit};
const engine=process.env.ENGINE||'chromium';
const browser=await engines[engine].launch({headless:true,executablePath:process.env.ENGINE_BIN||undefined});
const results=[];
try {
 for(const width of [320,390,768,1024,1440])for(const colorScheme of ['light','dark']){
  const context=await browser.newContext({viewport:{width,height:900},colorScheme,timezoneId:'UTC',locale:'en-US',serviceWorkers:'block'});
  const page=await context.newPage();const unexpected=[],errors=[];let dense=false;
  page.on('pageerror',e=>errors.push(e.message));
  await context.route('**/*',async route=>{
    const req=route.request(),u=new URL(req.url());
    if(u.origin!==origin){unexpected.push('external');return route.abort();}
    if(req.method()==='GET'&&assets.has(u.pathname))return route.fulfill({status:200,...assets.get(u.pathname)});
    let body;
    if(req.method()==='PROPFIND'&&u.pathname==='/dav/')body=xml(response('/dav/','<c:calendar-home-set><d:href>/dav/fixture/</d:href></c:calendar-home-set>'));
    if(req.method()==='PROPFIND'&&u.pathname==='/dav/fixture/')body=xml(response(collection,'<d:resourcetype><c:calendar/></d:resourcetype><d:displayname>Sample garden</d:displayname><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set>'));
    if(req.method()==='REPORT'&&u.pathname===collection)body=dense?denseReport:report;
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
  const nav=page.getByRole('navigation',{name:'Calendar sections'});
  assert.equal(await nav.evaluate(e=>getComputedStyle(e).position),'static');
  assert.equal(await nav.getByRole('button',{name:'Calendar',exact:true}).getAttribute('aria-current'),'page');
  await page.getByRole('button',{name:'Jump to event list'}).click();
  assert.equal(await page.evaluate(()=>document.activeElement.id),'agenda-heading');
  const more=page.locator('.board-more').first();await more.click();
  assert.equal(await page.evaluate(()=>document.activeElement.id),'agenda-heading');
  assert.equal(await page.locator('.events .event').count(),4);
  const row=page.locator('.events .event').filter({hasText:'Garden planning'});
  await row.click();await page.getByRole('dialog',{name:'Garden planning'}).waitFor();
  await page.getByRole('button',{name:'Close',exact:true}).click();
  assert.equal(await row.evaluate(e=>document.activeElement===e),true);
  const bar=page.locator('.board-bar').filter({hasText:'Garden planning'});
  await bar.click();await page.getByRole('dialog',{name:'Garden planning'}).waitFor();
  await page.keyboard.press('Escape');
  assert.equal(await bar.evaluate(e=>document.activeElement===e),true);
  await page.getByRole('button',{name:'Jump to event list'}).click();
  await page.keyboard.press('Tab');
  assert.equal(await page.evaluate(()=>document.activeElement.classList.contains('event')),true);
  const target=await page.evaluate(()=>{const e=document.activeElement,r=e.getBoundingClientRect();return document.elementFromPoint(r.left+r.width/2,Math.max(0,Math.min(innerHeight-1,r.top+r.height/2)))?.closest('button')===e});
  assert.equal(target,true,'Focused agenda action must be unobscured');

  await page.locator('.toolbar select').first().selectOption('Agenda');await capture('agenda');
  await page.locator('.events .event').filter({hasText:'Garden planning'}).click();await page.getByRole('dialog').waitFor();await capture('details');await page.getByRole('button',{name:'Close',exact:true}).click();
  await page.getByLabel('Search events').fill('no matching synthetic event');await page.getByText('No events to display.').waitFor();await capture('empty');await page.getByLabel('Search events').fill('');
  await page.locator('.toolbar select').first().selectOption('Week');await page.locator('.timeline').first().waitFor();
  const grid=page.getByRole('region',{name:'Calendar time grid'});
  const axes=()=>grid.evaluate(e=>{const r=e.getBoundingClientRect(),selected=e.querySelector('[data-selected-date]').getBoundingClientRect(),header=e.querySelector('.timeline-header').getBoundingClientRect(),hours=e.querySelector('.timeline-hours').getBoundingClientRect();return {left:e.scrollLeft,top:e.scrollTop,selected: selected.left>=r.left+hours.width-1&&selected.right<=r.left+e.clientWidth+1,header:Math.abs(header.top-r.top)<2,hours:Math.abs(hours.left-r.left)<2};});
  const initial=await axes();assert.equal(initial.selected,true,'Selected date must be visible on entry');assert.equal(initial.header,true,'Date header remains pinned');assert.equal(initial.hours,true,'Hour scale remains pinned');
  if(initial.left>1){
    assert.ok(initial.left>0,'Compact week must reveal selected date');
    await page.getByRole('button',{name:'Scroll to earlier dates'}).click();
    const earlier=await axes();assert.ok(earlier.left<initial.left);assert.equal(earlier.hours,true);
    await page.getByRole('button',{name:'Refresh',exact:true}).click();
    await page.getByRole('button',{name:'Refresh',exact:true}).waitFor();
    await page.waitForFunction(()=>!document.querySelector('header button:disabled'));
    assert.ok(Math.abs((await axes()).left-earlier.left)<2,'In-place refresh must preserve horizontal scroll');
    await page.getByRole('button',{name:'Scroll to later dates'}).click();
    assert.ok((await axes()).left>earlier.left);
    await page.getByRole('button',{name:'Show selected date'}).click();
    assert.equal((await axes()).selected,true);
    await page.getByLabel('Search events').fill('Reading hour');
    assert.equal(await grid.count(),0,'Search switches to results-only view');
    await page.getByLabel('Search events').fill('');
    await grid.waitFor();
    assert.equal((await axes()).selected,true,'Returning from search reveals selected date');
  }
  await capture('week');
  // Preserve the time scale and require a fully visible line, not a vertically clipped title.
  const brief=page.getByRole('button',{name:'Reading hour · 11:30 AM – 11:45 AM',exact:true});
  const compact=page.getByRole('button',{name:'Seed inventory · 12:00 PM – 12:30 PM',exact:true});
  for(const [block,height,lines] of [[brief,16,1],[compact,32,2]]){
    assert.equal(await block.count(),1);
    const measured=await block.evaluate(e=>{const r=e.getBoundingClientRect(),children=[...e.children].map(c=>{const b=c.getBoundingClientRect();return {top:b.top-r.top,bottom:b.bottom-r.top,height:b.height,lineHeight:parseFloat(getComputedStyle(c).lineHeight)}});return {height:r.height,children};});
    assert.ok(Math.abs(measured.height-height)<1,'Timed event duration geometry');
    assert.equal(measured.children.length,lines);
    for(const c of measured.children){assert.ok(c.height>=c.lineHeight&&c.top>=0&&c.bottom<=measured.height+0.5,'Timed event text must fit vertically');}
  }
  if(width===1440){
    await brief.click();await page.getByRole('dialog',{name:'Reading hour'}).waitFor();
    await page.keyboard.press('Escape');assert.equal(await brief.evaluate(e=>document.activeElement===e),true);
  }
  await page.getByRole('button',{name:'Jump to event list'}).click();assert.equal(await page.evaluate(()=>document.activeElement.id),'agenda-heading');
  assert.equal(await page.locator('.events .event').count(),5);
  for(const [view,state,count] of [['Day','day',4],['3 days','three-days',5]]){
    await page.locator('.toolbar select').first().selectOption(view);
    assert.equal(await grid.locator('.timeline-date-strip strong').count(),view==='Day'?1:3);
    const p=await axes();assert.equal(p.selected&&p.header&&p.hours,true);
    assert.equal(await page.locator('.events .event').count(),count);
    await capture(state);
  }
  dense=true;
  await page.getByRole('button',{name:'Refresh',exact:true}).click();
  await page.waitForFunction(()=>!document.querySelector('header button:disabled'));
  for(const [view,state,count] of [['Day','dense-day',19],['3 days','dense-three-days',20],['Week','dense-week',20]]){
    await page.locator('.toolbar select').first().selectOption(view);
    const summary=grid.getByRole('button',{name:/10 overlapping events on .*show event list/});
    const moreAllDay=page.getByRole('button',{name:'More all-day events in agenda'});
    await summary.waitFor();
    assert.equal(await summary.count(),1);
    assert.equal(await grid.locator('.time-block[title^="Overlap "]').count(),0);
    assert.equal(await grid.locator('.all-day-bar').count(),3);
    assert.equal(await page.locator('.events .event').count(),count);
    assert.equal(await page.locator('.events .event').filter({hasText:/^Overlap /}).count(),10);
    assert.equal(await page.locator('.events .event').filter({hasText:/^All day /}).count(),5);
    const geometry=await summary.evaluate(e=>{const r=e.getBoundingClientRect(),c=e.firstElementChild.getBoundingClientRect(),p=e.parentElement.getBoundingClientRect();return {height:r.height,width:r.width,slotWidth:p.width,contained:c.top>=r.top&&c.bottom<=r.bottom};});
    assert.ok(Math.abs(geometry.height-64)<1&&Math.abs(geometry.width-geometry.slotWidth)<2&&geometry.contained,'Dense summary retains interval and fits text');
    assert.ok(await moreAllDay.evaluate(e=>{const r=e.getBoundingClientRect();return r.height>=44&&r.left>=0&&r.right<=innerWidth&&!e.closest('.timeline-scroll');}));
    await capture(state);
    await summary.click();assert.equal(await page.evaluate(()=>document.activeElement.id),'agenda-heading');
    await moreAllDay.click();assert.equal(await page.evaluate(()=>document.activeElement.id),'agenda-heading');
  }
  assert.deepEqual(errors,[]);assert.deepEqual(unexpected,[]);
  await context.close();
 }
 assert.equal(results.length,100);
 for(const x of results){assert.ok(x.documentWidth<=x.width+1,'Page overflow: '+x.state);assert.ok(x.panels.every(p=>p.radius==='0px'),'Enclosing panel radius');assert.ok(x.targets.filter(t=>t.kind==='agenda').every(t=>t.height>=44),'Agenda target height');}
 await writeFile(out+'/'+engine+'.json',JSON.stringify(results,null,2),{flag:'wx',mode:0o600});console.log(engine+': '+results.length+' captures; no page errors or unmatched requests');
}finally{await browser.close();}
