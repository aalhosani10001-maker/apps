// قطعة فحص وهمية على الواي فاي: تختبر مسار الاتصال الحقيقي في التطبيق
const net = require('net'), { SimCar } = require('../www/sim.js');
net.createServer(s => { console.log('connected'); const c = new SimCar({ rpm: 720, delay: 1 }); c.onData = t => { for (let i = 0; i < t.length; i += 20) s.write(t.slice(i, i + 20)); }; let b = ''; s.on('data', d => { b += d; let i; while ((i = b.indexOf('\r')) >= 0) { c.write(b.slice(0, i)); b = b.slice(i + 1); } }); s.on('error', () => {}); }).listen(35000, '127.0.0.1');
