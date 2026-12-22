function collect(){
 const results=new Map()
 if(location.origin!=='https://x.com'||/^\/(messages|i\/chat|chat|compose|settings|login)(\/|$)/i.test(location.pathname))return []
 for(const post of document.querySelectorAll('article[data-testid="tweet"]')){
  if(post.closest('[role="dialog"]')||!post.getClientRects().length)continue
  const link=post.querySelector('time')?.closest('a')
  const m=link?.href.match(/^https:\/\/x\.com\/([a-zA-Z0-9_]{1,15})\/status\/([0-9]{1,20})(?:[?#].*)?$/)
  if(!m||results.has(m[2]))continue
  const el=post.querySelector('[data-testid="tweetText"]')
  const text=el&&!el.closest('[role="link"]')?el.innerText.slice(0,400):''
  results.set(m[2],{path:m[1]+'/status/'+m[2],text})
  if(results.size===8)break
 }
 return [...results.values()]
}
async function start(){
 const msg=document.querySelector('#msg'), foot=document.querySelector('footer'), a=document.querySelector('a')
 try{
 const [tab]=await browser.tabs.query({active:true,currentWindow:true})
 if(new URL(tab.url).origin!=='https://x.com')throw Error()
 const [{result:rows}]=await browser.scripting.executeScript({target:{tabId:tab.id},func:collect})
 if(!rows.length)throw Error()
 msg.textContent='Select up to eight loaded posts. Only links go through Open.'
 const chosen=new Set()
 rows.forEach(row=>{
 const label=document.createElement('label'),box=document.createElement('input')
 box.type='checkbox'
 box.onchange=()=>{
 if(box.checked)chosen.add(row);else chosen.delete(row)
 foot.hidden=!chosen.size
 a.href='pauserescue83921://batch?posts='+[...chosen].map(r=>r.path).join(',')
 }
 label.append(box,' @'+row.path.split('/')[0]+' · '+(row.text||'View original'))
 document.querySelector('main').append(label)
 })
 document.querySelector('button').onclick=async()=>{
 try{await navigator.clipboard.writeText(JSON.stringify([...chosen]));foot.querySelector('small').textContent='Copied. Open Pause → Safari → Paste.'}
 catch{foot.querySelector('small').textContent='Clipboard unavailable. Use Open links above.'}
 }
 }catch{msg.textContent='Open x.com in Safari, allow access and wait for posts to load. Then tap Pause again.'}
}
start()
