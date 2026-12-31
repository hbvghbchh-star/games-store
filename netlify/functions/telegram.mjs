export default async (req) => {
  if (req.method !== 'POST') return new Response('Method Not Allowed', { status: 405 });
  const token = process.env.TELEGRAM_BOT_TOKEN;
  const chatId = process.env.TELEGRAM_CHAT_ID;
  if (!token || !chatId) return Response.json({ ok:false, error:'Telegram is not configured' }, { status: 503 });
  let body;
  try { body = await req.json(); } catch { return Response.json({ ok:false, error:'Invalid JSON' }, { status:400 }); }
  const allowed = new Set(['new_order','payment_proof','new_message','status_change']);
  if (!allowed.has(body.type)) return Response.json({ ok:false, error:'Unsupported event' }, { status:400 });
  const labels = {new_order:'طلب جديد',payment_proof:'إثبات دفع جديد',new_message:'رسالة عميل جديدة',status_change:'تحديث حالة طلب'};
  const lines = [`🎮 GAMES STORE — ${labels[body.type]}`, `رقم الطلب: ${String(body.order_number||'—').slice(0,80)}`];
  if (body.total != null) lines.push(`الإجمالي: ${Number(body.total).toFixed(2)} EGP`);
  if (body.phone) lines.push(`الهاتف: ${String(body.phone).slice(0,30)}`);
  if (body.status) lines.push(`الحالة الجديدة: ${String(body.status).slice(0,50)}`);
  const response = await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({chat_id:chatId,text:lines.join('\n')})});
  const result = await response.json();
  return Response.json({ok:response.ok && result.ok===true}, {status:response.ok?200:502});
};
