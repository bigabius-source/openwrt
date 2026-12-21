const $=id=>document.getElementById(id);
function toast(s){const t=$('toast');t.textContent=s;t.classList.add('show');setTimeout(()=>t.classList.remove('show'),2800)}
function esc(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
async function api(action,body){const options={method:body===undefined?'GET':'POST',credentials:'same-origin'};if(body!==undefined){options.headers={'Content-Type':'application/json'};options.body=JSON.stringify(body)}const r=await fetch('/cgi-bin/api?action='+encodeURIComponent(action),options);const t=await r.text();let j;try{j=JSON.parse(t)}catch{throw new Error(t||'Некорректный ответ сервера')}if(!r.ok||j.error)throw new Error(j.error||'Ошибка запроса');return j}
function renderServers(data){
 const root=$('servers'),groups=data?.items||data?.Items||[];
 if(!groups.length){root.innerHTML='<p class="muted">Список серверов пока пуст. Проверь ссылку подписки или журнал Core.</p>';return}
 root.innerHTML=groups.map(g=>{
  const group=g.tag||g.Tag||'Группа',selected=g.selected||g.Selected||'',items=g.items||g.Items||[];
  const visible=items.filter(it=>it.isVisible!==false&&it.is_visible!==false);
  return '<section class="server-group"><div class="server-group-head"><strong>'+esc(group)+'</strong><div><small>'+visible.length+' серверов</small> <button class="ghost" data-test-group="'+esc(group)+'">Пинг</button></div></div><div class="server-list">'+visible.map(it=>{
   const tag=it.tag||it.Tag||'',name=it.tagDisplay||it.tag_display||tag,delay=it.urlTestDelay??it.url_test_delay??0,active=tag===selected||it.isSelected||it.is_selected;
   const latency=delay>0?(delay<1000?Math.round(delay)+' мс':(delay/1000).toFixed(1)+' с'):'—';
   return '<button class="server-option '+(active?'active':'')+'" data-group="'+esc(group)+'" data-outbound="'+esc(tag)+'"><span class="server-name">'+esc(name)+'</span><span class="server-meta">'+(active?'● ':'')+esc(latency)+'</span></button>';
  }).join('')+'</div></section>';
 }).join('');
}
async function refresh(){
 try{
  const s=await api('status'),core=s.core||{},state=core.coreState||core.core_state||'STOPPED',running=state!=='STOPPED'&&state!=='';
  $('state').textContent=running?'Core работает':'Core остановлен';$('dot').parentElement.classList.toggle('online',running);
  $('coreState').textContent=running?state:'Не запущен';$('coreMessage').textContent=running?'Получены данные от Hiddify Core':'Ожидание запуска';
  $('process').textContent=running?'Активен':'Нет';renderServers(s.proxies||{});
  const lr=await fetch('/cgi-bin/log',{credentials:'same-origin'});$('logs').textContent=lr.ok?(await lr.text()):'Журнал недоступен.';
 }catch(e){$('state').textContent='Нет связи с панелью';$('coreMessage').textContent=e.message}
}
$('start').onclick=async()=>{
 const value=$('subscription').value.trim();if(!value){toast('Сначала добавь ссылку подписки');return}
 try{toast('Запускаю Hiddify Core…');const body='subscription='+encodeURIComponent(btoa(unescape(encodeURIComponent(value))));const r=await fetch('/cgi-bin/start',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body,credentials:'same-origin'});const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось запустить Core');toast('Команда запуска отправлена');setTimeout(refresh,1800)}
 catch(e){toast(e.message);refresh()}
};
$('stop').onclick=async()=>{try{const r=await fetch('/cgi-bin/stop',{method:'POST',credentials:'same-origin'});const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось остановить Core');toast('Core остановлен');refresh()}catch(e){toast(e.message)}};
$('refresh').onclick=refresh;
$('testAll').onclick=async()=>{try{toast('Проверяю задержку серверов…');await api('urltest',{tag:'select'});setTimeout(refresh,1000)}catch(e){toast(e.message)}};
$('servers').addEventListener('click',async e=>{
 const server=e.target.closest('[data-outbound]'),test=e.target.closest('[data-test-group]');
 try{
  if(server){await api('select',{groupTag:server.dataset.group,outboundTag:server.dataset.outbound});toast('Сервер выбран');refresh()}
  else if(test){await api('urltest',{tag:test.dataset.testGroup});toast('Проверка задержки запущена');setTimeout(refresh,1200)}
 }catch(err){toast(err.message)}
});
refresh();setInterval(refresh,5000);
