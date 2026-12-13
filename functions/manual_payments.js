// Money moves outside this application. Only an authenticated business owner
// can attest receipt of funds; evidence never authorizes a payment by itself.
const {createHash} = require('node:crypto');
const v = require('./validation');
const hash = value => createHash('sha256').update(value).digest('hex');
const requireValue = v.requireValue;
const actions = ['saveGcashQr', 'createOrder', 'submitGcashPayment',
  'confirmGcashPayment', 'rejectGcashPayment', 'advanceOrder', 'markNotificationRead'];

function mobile(value) {
  let number = v.text(value, 20).replace(/[\s()+-]/g, '');
  if (number.startsWith('63')) number = `0${number.slice(2)}`;
  requireValue(/^09\d{9}$/.test(number), 'Enter a valid Philippine mobile number');
  return number;
}
function reference(value) {
  const result = v.text(value, 40).replace(/[\s-]/g, '');
  requireValue(/^\d{10,32}$/.test(result), 'Enter the numeric GCash reference (10–32 digits)');
  return result;
}
function image(value, maximum = 120 * 1024) {
  requireValue(typeof value === 'string' && value.length <= Math.ceil(maximum / 3) * 4 &&
    /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(value), 'Invalid image or image too large');
  const bytes = Buffer.from(value, 'base64');
  const png = bytes.subarray(0, 8).equals(Buffer.from([137,80,78,71,13,10,26,10]));
  const jpeg = bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
  requireValue(bytes.length > 16 && bytes.length <= maximum && (png || jpeg), 'Upload a PNG or JPEG image');
  return value;
}
function requiredText(value, maximum, message) {
  const result = v.text(value ?? '', maximum);
  requireValue(result.length > 0, message);
  return result;
}

function orderSchedule(hours, now = Date.now()) {
  const offset = 8 * 60 * 60 * 1000;
  const localNow = new Date(now + offset);
  const weekday = localNow.getUTCDay();
  const dateKey = `${localNow.getUTCFullYear()}-${String(localNow.getUTCMonth() + 1).padStart(2, '0')}-${String(localNow.getUTCDate()).padStart(2, '0')}`;
  const today = hours?.specialDates?.[dateKey] || hours?.weekly?.[weekday];
  const [openHour, openMinute] = String(today?.open || '08:00').split(':').map(Number);
  const [closeHour, closeMinute] = String(today?.close || '17:00').split(':').map(Number);
  const openAt = Date.UTC(localNow.getUTCFullYear(), localNow.getUTCMonth(), localNow.getUTCDate(), openHour, openMinute) - offset;
  const closeAt = Date.UTC(localNow.getUTCFullYear(), localNow.getUTCMonth(), localNow.getUTCDate(), closeHour, closeMinute) - offset;
  const closed = hours?.enabled === false || today?.closed === true || now < openAt || now >= closeAt;
  let availableAt = null;
  if (closed && hours?.enabled !== false) {
    for (let daysAhead = 0; daysAhead < 8 && !availableAt; daysAhead++) {
      const candidate = new Date(localNow.getTime() + daysAhead * 24 * 60 * 60 * 1000);
      const candidateKey = `${candidate.getUTCFullYear()}-${String(candidate.getUTCMonth() + 1).padStart(2, '0')}-${String(candidate.getUTCDate()).padStart(2, '0')}`;
      const candidateHours = hours?.specialDates?.[candidateKey] || hours?.weekly?.[candidate.getUTCDay()];
      if (candidateHours?.closed === true) continue;
      const [hour, minute] = String(candidateHours?.open || '08:00').split(':').map(Number);
      const opening = Date.UTC(candidate.getUTCFullYear(), candidate.getUTCMonth(), candidate.getUTCDate(), hour, minute) - offset;
      if (opening > now) availableAt = new Date(opening);
    }
  }
  const scheduleMessage = !closed ? '' : availableAt
    ? `Your order will be processed during open store hours. Estimated pickup or delivery is ${new Date(availableAt.getTime() + offset).toISOString().slice(0, 16).replace('T', ' ')} (Philippine time).`
    : 'Your order will be processed during open store hours.';
  return {closed, availableAt, scheduleMessage};
}

async function execute({tx, db, uid, input, profile, requestId, now}) {
  const ref = path => db.doc(path);
  const action = input.action;
  if (action === 'saveGcashQr') {
    const target = ref('store_settings/gcash');
    const old = (await tx.get(target)).data();
    requireValue(!old?.ownerId || old.ownerId === uid, 'Only this business owner can change its GCash settings');
    const enabled = input.enabled === true;
    const imageBase64 = input.imageBase64 ? image(input.imageBase64) : '';
    const accountName = v.text(input.accountName ?? '', 120);
    const mobileNumber = input.mobileNumber ? mobile(input.mobileNumber) : '';
    const businessName = v.text(input.businessName ?? '', 120);
    const ownerName = v.text(input.ownerName ?? '', 120);
    requireValue(!enabled || (imageBase64 && accountName && mobileNumber && businessName && ownerName),
      'Upload a QR code and complete all account and business details before enabling GCash');
    tx.set(target, {ownerId: uid, enabled, imageBase64, accountName, mobileNumber,
      businessName, ownerName, updatedBy: uid, updatedAt: now()});
    return {saved: true};
  }
  if (action === 'createOrder') {
    const settings = (await tx.get(ref('store_settings/gcash'))).data();
    const hours = (await tx.get(ref('store_settings/hours'))).data();
    const {closed, availableAt, scheduleMessage} = orderSchedule(hours);
    const method = input.paymentMethod;
    requireValue(['Cash', 'GCash'].includes(method), 'Invalid payment method');
    requireValue(['Pickup', 'Cash on delivery'].includes(input.deliveryMode), 'Invalid delivery mode');
    if (method === 'GCash') requireValue(settings?.enabled === true && settings.imageBase64 && settings.ownerId,
      'GCash is currently unavailable. Choose Cash or contact the owner.');
    const lines = input.items;
    requireValue(Array.isArray(lines) && lines.length > 0 && lines.length <= 100, 'Invalid cart');
    const docs = await tx.getAll(...lines.map(l => ref(`products/${v.id(l.productId)}`)));
    requireValue(docs.every(d => d.data()?.costConfirmed !== false), 'The owner must confirm product costs first');
    const sale = v.saleLines(lines, docs.map(d => d.data()));
    requireValue(method !== 'GCash' || sale.total > 0, 'GCash order total must be greater than zero');
    const customerName = requiredText(input.customerName, 120, 'Enter the customer name');
    const address = v.text(input.address ?? '', 500);
    requireValue(input.deliveryMode === 'Pickup' || address, 'Enter the delivery address');
    const id = `${uid}_${requestId}`;
    tx.create(ref(`customer_orders/${id}`), {customerId: uid, customerName,
      customerEmail: profile.email ?? '', address, items: sale.items.map(({unitCost, ...item}) => item),
      total: sale.total, deliveryMode: input.deliveryMode, paymentMethod: method,
      paymentReference: '', paymentStatus: 'pending',
      orderStatus: method === 'Cash' ? 'pending_approval' : 'pending_payment', status: 'pending',
      businessOwnerId: settings?.ownerId ?? '', businessName: settings?.businessName ?? '',
      ownerName: settings?.ownerName ?? '', receivingAccount: method === 'GCash' ? settings.mobileNumber : '',
      accountName: method === 'GCash' ? settings.accountName : '', storeClosedAtOrder: closed,
      estimatedFulfillmentAt: availableAt ? availableAt.toISOString() : null, scheduleMessage,
      createdAt: now(), updatedAt: now()});
    tx.create(ref(`order_financials/${id}`), {items: sale.items, cost: sale.cost, total: sale.total});
    if (method === 'GCash') tx.create(ref(`customer_orders/${id}/payment_instructions/gcash`), {
      imageBase64: settings.imageBase64, accountName: settings.accountName,
      mobileNumber: settings.mobileNumber, total: sale.total});
    return {id};
  }
  if (action === 'markNotificationRead') {
    const notificationRef = ref(`users/${uid}/notifications/${v.id(input.notificationId)}`);
    requireValue((await tx.get(notificationRef)).exists, 'Notification not found');
    tx.update(notificationRef, {readAt: now()});
    return {saved: true};
  }
  const orderId = v.id(input.orderId);
  const orderRef = ref(`customer_orders/${orderId}`);
  const order = (await tx.get(orderRef)).data();
  requireValue(order, 'Order not found');
  const notify = (kind, title, message) => tx.create(ref(`users/${order.customerId}/notifications/${orderId}_${requestId}`),
    {orderId, kind, title, message, createdAt: now(), readAt: null});
  if (action === 'submitGcashPayment') {
    requireValue(order.customerId === uid, 'This order belongs to another customer');
    requireValue(order.paymentMethod === 'GCash' && ['pending', 'rejected'].includes(order.paymentStatus),
      'This payment cannot be submitted in its current state');
    const paymentReference = reference(input.paymentReference);
    const imageBase64 = image(input.imageBase64, 600 * 1024);
    const claimRef = ref(`gcash_references/${hash(`${order.receivingAccount}:${paymentReference}`)}`);
    const claim = (await tx.get(claimRef)).data();
    requireValue(!claim || claim.orderId === orderId, 'This GCash reference has already been submitted for another order');
    if (!claim) tx.create(claimRef, {orderId, receivingAccount: order.receivingAccount, paymentReference, createdAt: now()});
    tx.create(ref(`customer_orders/${orderId}/payment_proofs/${requestId}`), {
      imageBase64, paymentReference, submittedBy: uid, submittedAt: now(), status: 'pending_verification'});
    tx.update(orderRef, {paymentReference, proofId: requestId, rejectionReason: '',
      paymentStatus: 'pending_verification', orderStatus: 'awaiting_payment_verification',
      submittedAt: now(), updatedAt: now()});
    return {id: requestId};
  }
  requireValue(profile.role === 'owner' && order.businessOwnerId === uid, 'Only the owner of this business can verify or process this order');
  if (action === 'advanceOrder') {
    const next = {payment_confirmed: 'processing', processing: 'ready', ready: 'completed'}[order.orderStatus];
    requireValue(order.paymentStatus === 'paid' && next && input.nextStatus === next, 'Verify payment first and follow the order processing sequence');
    tx.update(orderRef, {orderStatus: next, updatedAt: now(), processedBy: uid, [`${next}At`]: now()});
    notify('order', 'Order updated', `Your order is ${next === 'ready' ? 'ready for pickup or delivery' : next}.`);
    return {orderStatus: next};
  }
  requireValue(order.paymentMethod === 'GCash', 'This is not a GCash payment');
  if (action === 'confirmGcashPayment' && order.paymentStatus === 'paid') {
    requireValue(order.receiptId, 'Paid order has no receipt; contact support');
    return {id: order.receiptId};
  }
  requireValue(order.paymentStatus === 'pending_verification' && order.proofId, 'There is no payment awaiting verification');
  requireValue(input.proofId === order.proofId, 'A different payment submission is now active. Review it before verifying.');
  const proofRef = ref(`customer_orders/${orderId}/payment_proofs/${v.id(order.proofId)}`);
  const proof = (await tx.get(proofRef)).data();
  requireValue(proof && proof.paymentReference === order.paymentReference, 'Payment evidence is missing or inconsistent');
  if (action === 'rejectGcashPayment') {
    const reason = requiredText(input.reason, 500, 'Enter a rejection reason');
    tx.update(proofRef, {status: 'rejected', rejectionReason: reason, verifiedBy: uid, verifiedAt: now()});
    tx.update(orderRef, {paymentStatus: 'rejected', orderStatus: 'pending_payment', rejectionReason: reason,
      reviewedBy: uid, reviewedAt: now(), updatedAt: now()});
    notify('payment', 'Payment rejected', reason);
    return {rejected: true};
  }
  requireValue(action === 'confirmGcashPayment' && input.paymentReceived === true,
    'Independently check your GCash account and confirm that the full payment was received');
  const receiptId = `gcash_${hash(orderId).slice(0, 40)}`;
  const receiptRef = ref(`receipts/${receiptId}`);
  const financial = (await tx.get(ref(`order_financials/${orderId}`))).data();
  const claim = (await tx.get(ref(`gcash_references/${hash(`${order.receivingAccount}:${order.paymentReference}`)}`))).data();
  const existingReceipt = await tx.get(receiptRef);
  requireValue(!existingReceipt.exists && financial && claim?.orderId === orderId, 'Payment or receipt records are inconsistent');
  requireValue(financial.total === order.total && financial.total > 0, 'Order amount is invalid');
  const docs = await tx.getAll(...financial.items.map(item => ref(`products/${v.id(item.productId)}`)));
  docs.forEach((doc, i) => requireValue(doc.exists && doc.data().stock >= financial.items[i].quantity,
    `Not enough stock for ${financial.items[i].name}. Replenish stock before confirming.`));
  const record = {items: financial.items, cost: financial.cost, total: financial.total,
    amountPaid: financial.total, change: 0, method: 'GCash', paymentStatus: 'paid', paymentVerified: true,
    paymentReceipt: true, receiptNumber: `ATP-${hash(orderId).slice(0, 24).toUpperCase()}`,
    orderId, customer: order.customerName, customerName: order.customerName, customerId: order.customerId,
    businessOwnerId: uid, businessName: order.businessName, cashierId: uid,
    paymentReference: order.paymentReference, receivingAccount: order.receivingAccount,
    verifiedBy: uid, verifiedByName: order.ownerName, confirmedAt: now(), createdAt: now()};
  tx.create(ref(`sales/${receiptId}`), record);
  const {cost, items, ...receipt} = record;
  tx.create(receiptRef, {...receipt, items: items.map(({unitCost, ...item}) => item)});
  docs.forEach((doc, i) => {
    const stock = doc.data().stock - financial.items[i].quantity;
    tx.update(doc.ref, {stock, updatedAt: now()});
    tx.set(ref(`catalog/${doc.id}`), v.catalog({...doc.data(), stock, updatedAt: now()}));
    tx.create(db.collection('stock_movements').doc(), {productId: doc.id, productName: doc.data().name,
      delta: -financial.items[i].quantity, before: doc.data().stock, after: stock,
      reason: 'Verified GCash order', saleId: receiptId, userId: uid, createdAt: now()});
  });
  tx.update(proofRef, {status: 'paid', verifiedBy: uid, verifiedAt: now()});
  tx.update(orderRef, {paymentStatus: 'paid', orderStatus: 'payment_confirmed', status: 'confirmed',
    receiptId, saleId: receiptId, verifiedBy: uid, verifiedByName: order.ownerName,
    verifiedAt: now(), updatedAt: now()});
  notify('payment', 'Payment confirmed', 'Your GCash payment has been verified. Your digital receipt is available.');
  return {id: receiptId};
}
module.exports = {actions, execute, mobile, reference, image, orderSchedule};
