(()=> {
'use strict';
const gate=document.getElementById('authGate');
const form=document.getElementById('authForm');
const errorBox=document.getElementById('authError');
const password=document.getElementById('authPassword');
const nativeFetch=window.fetch.bind(window);
function showGate(message){
  const shouldFocus=!!gate?.hidden;
  document.body.classList.remove('auth-pending');
  document.body.classList.add('auth-required');
  if(gate)gate.hidden=false;
  if(errorBox&&message){errorBox.textContent=message;errorBox.hidden=false;}
  if(shouldFocus&&password)setTimeout(()=>password.focus(),0);
}
function hideGate(){
  document.body.classList.remove('auth-pending','auth-required');
  if(gate)gate.hidden=true;
}
window.fetch=async(...args)=>{
  const response=await nativeFetch(...args);
  const url=String(args[0]||'');
  if(response.status===401&&gate?.hidden&&!url.includes('/cgi-bin/auth-login'))showGate('Сеанс истёк. Войдите снова.');
  return response;
};
(async()=>{
  try{
    const response=await nativeFetch('/cgi-bin/auth-status',{credentials:'same-origin',cache:'no-store'});
    const state=await response.json();
    if(state.authenticated)hideGate();else showGate();
  }catch(_){showGate('Не удалось проверить сессию. Проверьте соединение с роутером.');}
})();
if(form)form.addEventListener('submit',async event=>{
  event.preventDefault();
  const button=form.querySelector('button[type="submit"]');
  const pass=password?.value||'';
  if(button)button.disabled=true;
  if(errorBox){errorBox.hidden=true;errorBox.textContent='';}
  try{
    const response=await nativeFetch('/cgi-bin/auth-login',{
      method:'POST',credentials:'same-origin',cache:'no-store',
      headers:{'Content-Type':'application/json'},
      body:JSON.stringify({username:'root',password:pass})
    });
    const result=await response.json();
    if(!response.ok||!result.ok)throw new Error(result.error||'Неверный логин или пароль.');
    if(password)password.value='';
    window.location.reload();
  }catch(err){showGate(err.message||'Не удалось выполнить вход.');}
  finally{if(button)button.disabled=false;}
});
const logout=document.getElementById('logoutButton');
if(logout)logout.addEventListener('click',async()=>{
  logout.disabled=true;
  try{await nativeFetch('/cgi-bin/auth-logout',{method:'POST',credentials:'same-origin',cache:'no-store'});}
  finally{window.location.reload();}
});
})();