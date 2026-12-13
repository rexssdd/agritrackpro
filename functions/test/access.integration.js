const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {createHash} = require('node:crypto');
const {initializeTestEnvironment, assertFails, assertSucceeds} = require('@firebase/rules-unit-testing');
const {doc, getDoc, setDoc, updateDoc, deleteDoc, collection, query, where, getDocs, serverTimestamp, writeBatch} = require('firebase/firestore');
const {initializeApp, deleteApp} = require('firebase/app');
const {getAuth, connectAuthEmulator, createUserWithEmailAndPassword} = require('firebase/auth');
const {getFunctions, connectFunctionsEmulator, httpsCallable} = require('firebase/functions');
const projectId = 'demo-agritrack';
let env;
const apps = [];
const users = {};

before(async () => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run with firebase emulators:exec. Never run against production.');
  env = await initializeTestEnvironment({projectId, firestore: {rules: fs.readFileSync('../firestore.rules', 'utf8')}});
  await env.clearFirestore();
  for (const role of ['owner','admin','cashier','inventory','customer','staff','disabled','otherCustomer','otherOwner']) {
    const app = initializeApp({projectId, apiKey: 'demo-key', authDomain: `${projectId}.firebaseapp.com`}, role);
    apps.push(app);
    const auth = getAuth(app);
    connectAuthEmulator(auth, 'http://127.0.0.1:9099', {disableWarnings: true});
    const credential = await createUserWithEmailAndPassword(auth, `${role}-${Date.now()}@example.test`, 'emulator-password');
    const functions = getFunctions(app);
    connectFunctionsEmulator(functions, '127.0.0.1', 5001);
    users[role] = {uid: credential.user.uid, call: httpsCallable(functions, 'storeOperation')};
  }
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    for (const [role, user] of Object.entries(users)) await setDoc(doc(db, 'users', user.uid), {
      role: role === 'otherCustomer' ? 'customer' : role === 'otherOwner' ? 'owner' : role, active: role !== 'disabled'});
    await setDoc(doc(db, 'products', 'rice'), {name:'Rice',description:'Rice seeds supplied in bags for planting.',category:'Seeds',unit:'bag',price:100,cost:60,stock:10,reorderLevel:2,active:true});
    await setDoc(doc(db, 'catalog', 'rice'), {name:'Rice',description:'Rice seeds supplied in bags for planting.',category:'Seeds',unit:'bag',price:100,stock:10,reorderLevel:2,active:true});
  });
});
after(async () => {
  await Promise.all(apps.map(deleteApp));
  if (env) await env.cleanup();
});
const client = role => env.authenticatedContext(users[role].uid).firestore();
let sequence = 0;
const call = (role, action, data = {}, requestId) => users[role].call({action, ...data, requestId: requestId ?? `test-${++sequence}`});
const approveCashOrder = (role, id) => updateDoc(doc(client(role), 'customer_orders', id), {
  status: 'approved', orderStatus: 'approved', approvedBy: users[role].uid,
  approvedAt: serverTimestamp(), updatedAt: serverTimestamp(),
});

test('customers can place a two-product cash order without writing stock or payments', async t => {
  const uid = users.customer.uid;
  const email = 'customer@example.test';
  const db = env.authenticatedContext(uid, {email}).firestore();
  const ref = key => doc(db, 'customer_orders', uid + '_' + key);
  const items = Array.from({length: 2}, (_, i) => ({
    productId: 'cash-order-item-' + i, name: 'Cash order item ' + i,
    unit: 'pcs', price: 10.15, subtotal: 20.30, quantity: 2,
  }));
  const hoursRef = context => doc(context.firestore(), 'store_settings', 'hours');
  t.after(() => env.withSecurityRulesDisabled(context => deleteDoc(hoursRef(context))));
  await env.withSecurityRulesDisabled(async context => {
    await setDoc(hoursRef(context), {
      weekly: Object.fromEntries(Array.from({length: 7}, (_, i) =>
        [String(i), {open: '00:00', close: '24:00', closed: false}])),
    });
    for (const item of items) {
      await setDoc(doc(context.firestore(), 'products', item.productId),
        {name: item.name, unit: item.unit, price: item.price, stock: 4, active: true, cost: 5});
    }
  });
  const data = (overrides = {}) => ({customerId: uid, customerName: 'Farmer',
    customerEmail: email, address: 'Market Road', deliveryMode: 'Cash on delivery',
    paymentMethod: 'Cash', paymentReference: '', paymentStatus: 'pending',
    orderStatus: 'pending_approval', status: 'pending', total: 40.60, items,
    storeClosedAtOrder: false, scheduleMessage: '',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides});
  await assertSucceeds(getDoc(ref('placed')));
  await assertFails(setDoc(ref('tampered-total'), data({total: 1})));
  await assertFails(setDoc(ref('self-paid'), data({paymentStatus: 'paid'})));
  await assertFails(setDoc(ref('duplicate'), data({items: [items[0], items[0]]})));
  await env.withSecurityRulesDisabled(context => updateDoc(hoursRef(context), {enabled: false}));
  await assertFails(setDoc(ref('closed-without-notice'), data()));
  const closed = ref('placed-while-closed');
  const scheduleMessage = 'Your order will be processed during open store hours.';
  await assertSucceeds(setDoc(closed, data({storeClosedAtOrder: true, scheduleMessage})));
  const pending = (await getDoc(closed)).data();
  assert.equal(pending.status, 'pending');
  assert.equal(pending.orderStatus, 'pending_approval');
  assert.equal(pending.scheduleMessage, scheduleMessage);
  await assertFails(approveCashOrder('owner', closed.id));
  await env.withSecurityRulesDisabled(context => updateDoc(hoursRef(context), {enabled: true}));
  await assertFails(approveCashOrder('customer', closed.id));
  await assertFails(approveCashOrder('cashier', closed.id));
  await assertSucceeds(approveCashOrder('owner', closed.id));
  const approved = (await getDoc(closed)).data();
  assert.equal(approved.status, 'approved');
  assert.equal(approved.paymentStatus, 'pending');
  await assertSucceeds(setDoc(ref('placed'), data()));
  const cashierOrder = await getDoc(doc(client('cashier'), 'customer_orders', ref('placed').id));
  assert.equal(cashierOrder.data().status, 'pending');
  assert.equal(cashierOrder.data().total, 40.60);
  await assertFails(getDoc(doc(client('otherCustomer'), 'customer_orders', ref('placed').id)));
  const product = await getDoc(doc(client('owner'), 'products', items[0].productId));
  assert.equal(product.data().stock, 4);
});

test('owners can save weekly hours directly while special dates stay intact', async () => {
  const weekly = Object.fromEntries(Array.from({length: 7}, (_, day) =>
    [String(day), {open: '08:30', close: '17:45', closed: false}]));
  const hours = {
    enabled: true,
    weekly,
    updatedBy: users.owner.uid,
    updatedAt: serverTimestamp(),
  };
  const ref = role => doc(client(role), 'store_settings', 'hours');
  await assertFails(setDoc(ref('customer'), {...hours, updatedBy: users.customer.uid}));
  await assertSucceeds(setDoc(ref('owner'), hours, {mergeFields: Object.keys(hours)}));
  const specialDates = {'2026-12-25': {closed: true}};
  await env.withSecurityRulesDisabled(context =>
    updateDoc(doc(context.firestore(), 'store_settings', 'hours'), {specialDates}));
  const changed = {...hours, weekly: {...weekly, '0': {...weekly['0'], close: '19:00'}}};
  await assertFails(updateDoc(ref('owner'), {...changed, specialDates: {}}));
  await assertSucceeds(setDoc(ref('owner'), changed, {mergeFields: Object.keys(changed)}));
  const saved = (await getDoc(ref('customer'))).data();
  assert.deepEqual(saved.weekly, changed.weekly);
  assert.deepEqual(saved.specialDates, specialDates);
  await env.withSecurityRulesDisabled(context =>
    setDoc(doc(context.firestore(), 'store_settings', 'hours'), {
      enabled: true,
      weekly: Object.fromEntries(Object.keys(weekly).map(day =>
        [day, {open: '00:00', close: '24:00', closed: false}])),
    }));
});

test('customer orders are queued and cashier sales are blocked while closed', async t => {
  const hours = await getDoc(doc(client('owner'), 'store_settings', 'hours'));
  const setEnabled = enabled => env.withSecurityRulesDisabled(context =>
    updateDoc(doc(context.firestore(), 'store_settings', 'hours'), {enabled}));
  t.after(() => setEnabled(hours.data().enabled));
  await setEnabled(false);
  const order = await call('customer', 'createOrder', {
      items: [{productId: 'rice', quantity: 1}],
      deliveryMode: 'Pickup',
      paymentMethod: 'Cash',
      customerName: 'Farmer',
    });
  const queued = (await getDoc(doc(client('customer'), 'customer_orders', order.data.id))).data();
  assert.equal(queued.orderStatus, 'pending_approval');
  assert.match(queued.scheduleMessage, /processed during open store hours/);
  await assertSucceeds(getDoc(doc(client('staff'), 'store_settings', 'hours')));
  await assertFails(getDoc(doc(client('staff'), 'store_settings', 'gcash')));
  await assert.rejects(
    call('cashier', 'checkout', {
      items: [{productId: 'rice', quantity: 1}],
      method: 'Cash',
      amountPaid: 100,
    }),
    {message: 'Store is closed'},
  );
});

test('roles cannot read costs, write stock directly, or escalate themselves', async () => {
  await assertSucceeds(getDoc(doc(client('owner'), 'products', 'rice')));
  for (const role of ['cashier','inventory','customer','staff']) {
    const db = client(role);
    await assertSucceeds(getDoc(doc(db, 'catalog', 'rice')));
    await assertFails(getDoc(doc(db, 'products', 'rice')));
    await assertFails(setDoc(doc(db, 'sales', 'forged'), {total: 0}));
    await assertFails(updateDoc(doc(db, 'catalog', 'rice'), {stock: 999}));
    await assertFails(updateDoc(doc(db, 'users', users[role].uid), {role:'owner'}));
  }
  await assertFails(getDoc(doc(client('disabled'), 'catalog', 'rice')));
});
test('inventory staff can atomically adjust stock without changing prices or costs', async () => {
  const adjust = (role, id, before, after, {price, omitAudit = false} = {}) => {
    const db = client(role);
    const batch = writeBatch(db);
    const stock = {stock: after, updatedAt: serverTimestamp()};
    batch.update(doc(db, 'products', 'rice'), {...stock, lastStockMovementId: id,
      ...(price === undefined ? {} : {price})});
    batch.update(doc(db, 'catalog', 'rice'), stock);
    batch.set(doc(db, 'stock_movements', id), {productId: 'rice', productName: 'Rice',
      before, after, delta: after - before, reason: 'Count correction',
      userId: users[role].uid, createdAt: serverTimestamp()});
    if (!omitAudit) batch.set(doc(db, 'audit_logs', id), {action: 'adjustStock',
      actorUid: users[role].uid, actorRole: role, summary: 'adjustStock completed',
      targetId: 'rice', createdAt: serverTimestamp()});
    return batch.commit();
  };
  await assertFails(adjust('customer', 'customer-adjustment', 10, 13));
  await assertFails(adjust('inventory', 'forged-price', 10, 13, {price: 1}));
  await assertFails(adjust('inventory', 'missing-audit', 10, 13, {omitAudit: true}));
  await assertFails(adjust('inventory', 'negative-stock', 10, -1));
  await assertSucceeds(adjust('inventory', 'inventory-adjustment', 10, 13));
  const product = await getDoc(doc(client('owner'), 'products', 'rice'));
  const catalog = await getDoc(doc(client('customer'), 'catalog', 'rice'));
  const movement = await getDoc(doc(client('inventory'), 'stock_movements', 'inventory-adjustment'));
  const audit = await getDoc(doc(client('admin'), 'audit_logs', 'inventory-adjustment'));
  assert.equal(product.data().cost, 60);
  assert.equal(product.data().price, 100);
  assert.equal(product.data().stock, 13);
  assert.equal(catalog.data().stock, 13);
  assert.equal(movement.data().delta, 3);
  assert.equal(audit.data().actorUid, users.inventory.uid);
  await assertFails(adjust('inventory', 'stale-stock', 10, 14));
  await assertSucceeds(adjust('inventory', 'inventory-restore', 13, 10));
});
test('admin controls staff inventory access', async () => {
  const product = {name:'Staff test',description:'Seed bags used for the staff inventory test.',category:'Seeds',unit:'bag',price:100,cost:0,stock:0,reorderLevel:2,active:true};
  await assert.rejects(call('staff','saveProduct',{id:'staff-product',product}));
  await assertFails(getDocs(collection(client('staff'),'stock_movements')));
  await assertSucceeds(updateDoc(doc(client('admin'),'users',users.staff.uid),
    {inventoryAccess:true,updatedAt:serverTimestamp()}));
  await call('staff','saveProduct',{id:'staff-product',product});
  await assertSucceeds(getDocs(collection(client('staff'),'stock_movements')));
  await assertSucceeds(updateDoc(doc(client('admin'),'users',users.staff.uid),
    {inventoryAccess:false,updatedAt:serverTimestamp()}));
  await assert.rejects(call('staff','adjustStock',{id:'rice',delta:1,reason:'Revoked'}));
});
test('admin assigns a workspace, owner and non-admin cannot', async () => {
  const fields = {role: 'inventory', updatedAt: serverTimestamp()};
  await assertSucceeds(updateDoc(doc(client('admin'), 'users', users.staff.uid), fields));
  const assigned = await getDoc(doc(client('staff'), 'users', users.staff.uid));
  assert.equal(assigned.data().role, 'inventory');
  assert.equal(assigned.data().active, true);
  await assertFails(updateDoc(doc(client('admin'), 'users', users.admin.uid), fields));
  await assertFails(updateDoc(doc(client('owner'), 'users', users.staff.uid), fields));
  await assertFails(updateDoc(doc(client('cashier'), 'users', users.customer.uid), fields));
});
test('admin manages account access including the owner, but not business data', async () => {
  await assertSucceeds(getDocs(collection(client('admin'), 'users')));
  await assertSucceeds(getDoc(doc(client('admin'), 'products', 'rice')));
  await assertSucceeds(getDocs(collection(client('admin'), 'sales')));
  await assertSucceeds(getDocs(collection(client('admin'), 'expenses')));
  await assertSucceeds(getDocs(collection(client('admin'), 'stock_movements')));
  await assertFails(updateDoc(doc(client('admin'), 'products', 'rice'),
    {stock:999}));
  await assertSucceeds(updateDoc(doc(client('admin'), 'users', users.owner.uid),
    {active:false, updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(client('admin'), 'users', users.owner.uid),
    {active:true, role:'owner', updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(client('admin'), 'users', users.admin.uid),
    {active:false, updatedAt:serverTimestamp()}));
});
test('trusted checkout is idempotent, hides costs and deducts stock once', async () => {
  const payload = {items:[{productId:'rice',quantity:2,price:1}],method:'Cash',amountPaid:250,customer:'Farmer'};
  const first = await call('cashier','checkout',payload,'checkout-once');
  const second = await call('cashier','checkout',payload,'checkout-once');
  assert.equal(first.data.id, second.data.id);
  const product = await getDoc(doc(client('owner'),'products','rice'));
  assert.equal(product.data().stock, 8);
  const sale = await getDoc(doc(client('owner'),'sales',first.data.id));
  assert.equal(sale.data().total, 200);
  assert.equal(sale.data().cost, 120);
  const receipt = await getDoc(doc(client('cashier'),'receipts',first.data.id));
  assert.equal('cost' in receipt.data(), false);
  assert.equal('unitCost' in receipt.data().items[0], false);
  await assertFails(getDoc(doc(client('customer'),'receipts',first.data.id)));
  const receipts = await getDocs(query(collection(client('cashier'),'receipts'),where('cashierId','==',users.cashier.uid)));
  assert.equal(receipts.size, 1);
  await assertFails(getDocs(collection(client('cashier'),'receipts')));
});

test('free cashier checkout saves two lines and deducts stock atomically', async () => {
  const ids = ['free-seed', 'free-tool'];
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    for (const id of ids) {
      const product = {name: id, unit: 'pcs', price: 10.15, stock: 3, active: true};
      await setDoc(doc(db, 'products', id), {...product, cost: 4});
      await setDoc(doc(db, 'catalog', id), product);
    }
  });
  const db = client('cashier');
  const uid = users.cashier.uid;
  const receipt = id => doc(db, 'receipts', id);
  const writeSale = (key, {total = 30.45, omitMovement = false} = {}) => {
    const id = uid + '_' + key;
    const batch = writeBatch(db);
    const items = ids.map((productId, index) => {
      const quantity = index + 1;
      const stock = 3 - quantity;
      const fields = {stock, updatedAt: serverTimestamp()};
      batch.update(doc(db, 'products', productId), {...fields, lastSaleId: id});
      batch.update(doc(db, 'catalog', productId), fields);
      if (!omitMovement) batch.set(doc(db, 'stock_movements', id + '_' + productId), {
        productId, productName: productId, before: 3, after: stock, delta: -quantity,
        reason: 'Sale', saleId: id, userId: uid, createdAt: serverTimestamp(),
      });
      return {productId, name: productId, unit: 'pcs', quantity, price: 10.15, subtotal: index ? 20.30 : 10.15};
    });
    const sale = {cashierId: uid, customer: '', paymentReference: '', method: 'Cash',
      paymentVerified: true, amountPaid: 40, total,
      change: Math.round((40 - total) * 100) / 100, costRecorded: false,
      items, createdAt: serverTimestamp()};
    batch.set(doc(db, 'sales', id), sale);
    batch.set(receipt(id), sale);
    return batch.commit();
  };
  await assertSucceeds(getDoc(receipt(uid + '_completed')));
  await assertFails(writeSale('wrong-total', {total: 10}));
  await assertFails(writeSale('missing-movement', {omitMovement: true}));
  const hours = enabled => env.withSecurityRulesDisabled(context =>
    updateDoc(doc(context.firestore(), 'store_settings', 'hours'), {enabled}));
  await hours(false);
  try {
    await assertFails(writeSale('closed'));
  } finally {
    await hours(true);
  }
  const today = new Date(Date.now() + 8 * 3600000).toISOString().slice(0, 10);
  const exceptions = specialDates => env.withSecurityRulesDisabled(context =>
    updateDoc(doc(context.firestore(), 'store_settings', 'hours'), {specialDates}));
  await exceptions({[today]: {closed: true}});
  try {
    await assertFails(writeSale('closed-for-special-date'));
  } finally {
    await exceptions({});
  }
  await assertSucceeds(writeSale('completed'));
  await assertFails(writeSale('completed'));
  const saved = (await getDoc(receipt(uid + '_completed'))).data();
  assert.equal(saved.total, 30.45);
  assert.equal(saved.costRecorded, false);
  assert.equal('cost' in saved, false);
  const sale = role => doc(client(role), 'sales', uid + '_completed');
  const costEntry = (role, cost) => ({
    cost, costRecorded: true, costSource: 'owner_entry',
    costUpdatedBy: users[role].uid, costUpdatedAt: serverTimestamp(),
  });
  await assertFails(updateDoc(sale('cashier'), costEntry('cashier', 12)));
  await assertFails(updateDoc(sale('admin'), costEntry('admin', 12)));
  await assertFails(updateDoc(sale('owner'), {...costEntry('owner', 12), total: 1}));
  await assertFails(updateDoc(sale('owner'), costEntry('owner', -1)));
  await assertSucceeds(updateDoc(sale('owner'), costEntry('owner', 12)));
  await assertSucceeds(updateDoc(sale('owner'), costEntry('owner', 12.50)));
  assert.equal((await getDoc(sale('admin'))).data().cost, 12.50);
  await assertFails(getDoc(sale('cashier')));
  assert.equal('cost' in (await getDoc(receipt(uid + '_completed'))).data(), false);
  for (const [index, id] of ids.entries()) {
    assert.equal((await getDoc(doc(db, 'catalog', id))).data().stock, 2 - index);
    const product = (await getDoc(doc(client('owner'), 'products', id))).data();
    assert.equal(product.stock, 2 - index);
    assert.equal(product.cost, 4);
  }
});
test('payments, role restrictions, negative stock and adjustment audit are enforced', async () => {
  const payload = {items:[{productId:'rice',quantity:1}],method:'GCash',amountPaid:100};
  const movements = collection(client('inventory'),'stock_movements');
  const before = (await getDocs(movements)).size;
  await assert.rejects(call('cashier','checkout',payload));
  await assert.rejects(call('inventory','checkout',{...payload,method:'Cash'}));
  await assert.rejects(call('customer','adjustStock',{id:'rice',delta:1,reason:'Forged'}));
  await assert.rejects(call('inventory','adjustStock',{id:'rice',delta:-999,reason:'Invalid'}));
  await call('inventory','adjustStock',{id:'rice',delta:5,reason:'Restock'});
  const product = await getDoc(doc(client('owner'),'products','rice'));
  assert.equal(product.data().stock, 13);
  assert.equal((await getDocs(movements)).size, before + 1);
  await assert.rejects(call('cashier','checkout',{...payload,paymentVerified:true,paymentReference:'GCASH-123'}));
});
test('inventory product edits preserve hidden costs and stock; expenses accept dates', async () => {
  await call('inventory','saveProduct',{id:'rice', product:{name:'Rice updated',description:'Rice seed bags with updated inventory details.',category:'Seeds',unit:'bag',price:110,cost:1,stock:999,reorderLevel:2,active:true}});
  const product = await getDoc(doc(client('owner'),'products','rice'));
  assert.equal(product.data().cost,60);
  assert.equal(product.data().stock,13);
  const date = '2026-01-05T00:00:00.000Z';
  await call('inventory','addExpense',{description:'Delivery',category:'Delivery',amount:100,date},'dated-expense');
  const expense = await getDoc(doc(client('owner'),'expenses','dated-expense'));
  assert.equal(expense.data().createdAt.toDate().toISOString(),date);
  await assert.rejects(call('cashier','addExpense',{description:'No access',category:'Other',amount:10,date}));
});

test('owner and inventory can add products and update catalog photos directly', async () => {
  const photo = 'https://res.cloudinary.com/example/image/upload/product.jpg';
  const save = (role, id, saveId, {create = false, active = true, imageUrl = '', privateFields = {}} = {}) => {
    const db = client(role);
    const batch = writeBatch(db);
    const published = {name: 'Test fertilizer', category: 'Fertilizer',
      description: 'Fertilizer for vegetables.', unit: 'bag', price: 80, stock: 4,
      reorderLevel: 2, active, imageBase64: '', imageUrl, updatedAt: serverTimestamp()};
    const product = {...published, lastProductSaveId: saveId, ...privateFields};
    const ref = doc(db, 'products', id);
    if (create) {
      batch.set(ref, product);
      batch.set(doc(db, 'stock_movements', saveId), {
        productId: id, productName: published.name, before: 0, after: 4, delta: 4,
        reason: 'Opening stock', userId: users[role].uid, createdAt: serverTimestamp(),
      });
    } else {
      delete product.stock;
      batch.update(ref, product);
    }
    batch.set(doc(db, 'catalog', id), published);
    batch.set(doc(db, 'audit_logs', saveId), {action: 'saveProduct',
      summary: 'saveProduct completed', actorUid: users[role].uid, actorRole: role,
      targetId: id, createdAt: serverTimestamp()});
    return batch.commit();
  };
  await assertSucceeds(save('inventory', 'inventory-product', 'inventory-create',
    {create: true, privateFields: {cost: 0, costConfirmed: false}}));
  await assertSucceeds(save('owner', 'owner-product', 'owner-create',
    {create: true, privateFields: {cost: 40, costConfirmed: true}}));
  await assertFails(save('inventory', 'owner-product', 'inventory-cost',
    {imageUrl: photo, privateFields: {cost: 1}}));
  await assertFails(updateDoc(doc(client('inventory'), 'catalog', 'owner-product'), {imageUrl: photo}));
  await assertSucceeds(save('inventory', 'owner-product', 'inventory-photo', {imageUrl: photo}));
  const nextPhoto = photo.replace('product.jpg', 'new-photo.jpg');
  await assertSucceeds(save('owner', 'owner-product', 'owner-photo',
    {imageUrl: nextPhoto, privateFields: {cost: 40, costConfirmed: true}}));
  const product = (await getDoc(doc(client('owner'), 'products', 'owner-product'))).data();
  const customerCatalog = (await getDoc(doc(client('customer'), 'catalog', 'owner-product'))).data();
  assert.equal(product.cost, 40);
  assert.equal(product.stock, 4);
  assert.equal(product.imageUrl, nextPhoto);
  assert.equal(customerCatalog.imageUrl, nextPhoto);
  assert.equal('cost' in customerCatalog, false);
  const opening = await getDoc(doc(client('inventory'), 'stock_movements', 'inventory-create'));
  assert.equal(opening.data().delta, 4);
  await assertSucceeds(save('inventory', 'inventory-product', 'inventory-archive', {active: false}));
  await assertFails(save('inventory', 'inventory-product', 'inventory-unarchive'));
  await assertSucceeds(save('owner', 'inventory-product', 'owner-unarchive'));
  const unarchived = (await getDoc(doc(client('owner'), 'products', 'inventory-product'))).data();
  const unarchivedCatalog = (await getDoc(doc(client('customer'), 'catalog', 'inventory-product'))).data();
  assert.equal(unarchived.active, true);
  assert.equal(unarchivedCatalog.active, true);
  assert.equal(unarchived.stock, 4);
  assert.equal(unarchived.costConfirmed, false);
});

test('concurrent checkouts cannot sell the same final unit twice', async () => {
  await env.withSecurityRulesDisabled(async context => {
    await setDoc(doc(context.firestore(),'products','last-unit'), {name:'Last unit',category:'Seeds',unit:'bag',price:100,cost:50,stock:1,reorderLevel:1,active:true});
  });
  const payload = {items:[{productId:'last-unit',quantity:1}],method:'Cash',amountPaid:100};
  const results = await Promise.allSettled([call('cashier','checkout',payload),call('cashier','checkout',payload)]);
  assert.equal(results.filter(result => result.status === 'fulfilled').length,1);
  assert.equal((await getDoc(doc(client('owner'),'products','last-unit'))).data().stock,0);
});

const testImage = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZXkAAAAASUVORK5CYII=';
const settings = {enabled:true,imageBase64:testImage,accountName:'Account name',mobileNumber:'09171234567',businessName:'Integration farm',ownerName:'Verified owner'};
async function createGcash(role = 'customer') {
  return (await call(role,'createOrder',{items:[{productId:'rice',quantity:1,price:0.01}],
    deliveryMode:'Pickup',paymentMethod:'GCash',customerName:'Test customer',total:0.01})).data.id;
}
test('owner QR setup validates images, account details, ownership and availability', async () => {
  await assert.rejects(call('customer','saveGcashQr',settings));
  await assert.rejects(call('owner','saveGcashQr',{...settings,imageBase64:'not-an-image'}));
  await assert.rejects(call('owner','saveGcashQr',{...settings,mobileNumber:'123'}));
  await assert.rejects(createGcash());
  await call('owner','saveGcashQr',settings);
  await assert.rejects(call('otherOwner','saveGcashQr',settings));
});
test('proof submission never confirms payment and is private', async () => {
  const orderId = await createGcash();
  await assert.rejects(call('cashier','confirmOrder',{orderId,paymentVerified:true}));
  await assert.rejects(call('owner','confirmOrder',{orderId,paymentVerified:true}));
  await assert.rejects(call('owner','advanceOrder',{orderId,nextStatus:'processing'}));
  await assertFails(updateDoc(doc(client('customer'),'customer_orders',orderId),{paymentStatus:'paid'}));
  await assert.rejects(call('otherCustomer','submitGcashPayment',{orderId,paymentReference:'1234567890123',imageBase64:testImage}));
  await call('customer','submitGcashPayment',{orderId,paymentReference:'1234567890123',imageBase64:testImage},'proof-private');
  const order = (await getDoc(doc(client('customer'),'customer_orders',orderId))).data();
  const ownOrders = await assertSucceeds(getDocs(query(
    collection(client('customer'),'customer_orders'),where('customerId','==',users.customer.uid))));
  assert.ok(ownOrders.docs.some(document => document.id === orderId));
  assert.ok(ownOrders.docs.every(document => document.data().customerId === users.customer.uid));
  const otherOrders = await assertSucceeds(getDocs(query(
    collection(client('otherCustomer'),'customer_orders'),where('customerId','==',users.otherCustomer.uid))));
  assert.equal(otherOrders.size, 0);
  await assertFails(getDocs(collection(client('customer'),'customer_orders')));
  await assertFails(getDocs(query(collection(client('otherCustomer'),'customer_orders'),
    where('customerId','==',users.customer.uid))));
  assert.equal(order.paymentStatus,'pending_verification');
  assert.equal(order.orderStatus,'awaiting_payment_verification');
  assert.equal(order.total,110);
  assert.equal('imageBase64' in order,false);
  for (const role of ['cashier','staff','otherCustomer','otherOwner']) {
    await assertFails(getDoc(doc(client(role),`customer_orders/${orderId}/payment_proofs/proof-private`)));
    await assertFails(getDoc(doc(client(role),`customer_orders/${orderId}/payment_instructions/gcash`)));
    await assert.rejects(call(role,'confirmGcashPayment',{orderId,proofId:'proof-private',paymentReceived:true}));
  }
  await assertSucceeds(getDoc(doc(client('owner'),`customer_orders/${orderId}/payment_proofs/proof-private`)));
  await assertSucceeds(getDoc(doc(client('customer'),`customer_orders/${orderId}/payment_proofs/proof-private`)));
  await assertFails(setDoc(doc(client('customer'),`customer_orders/${orderId}/payment_proofs/forged`),{imageBase64:testImage}));
  await assert.rejects(call('owner','rejectGcashPayment',{orderId,proofId:'proof-private',reason:'  '}));
  await call('owner','rejectGcashPayment',{orderId,proofId:'proof-private',reason:'Amount not received'});
  assert.equal((await getDoc(doc(client('customer'),'customer_orders',orderId))).data().paymentStatus,'rejected');
  await call('customer','submitGcashPayment',{orderId,paymentReference:'1234567890123',imageBase64:testImage},'resubmitted-proof');
  await assert.rejects(call('owner','confirmGcashPayment',{orderId,proofId:'proof-private',paymentReceived:true}));
  const otherId = await createGcash('otherCustomer');
  await assert.rejects(call('otherCustomer','submitGcashPayment',{orderId:otherId,paymentReference:'1234-567890123',imageBase64:testImage}));
});
test('concurrent approvals create one shared immutable receipt and deduct stock once', async () => {
  const orderId = await createGcash();
  await call('customer','submitGcashPayment',{orderId,paymentReference:'2234567890123',imageBase64:testImage},'proof-approve');
  const originalTotal = (await getDoc(doc(client('customer'),'customer_orders',orderId))).data().total;
  await call('owner','saveGcashQr',{...settings,accountName:'New account',mobileNumber:'09179876543'});
  const instructions = (await getDoc(doc(client('customer'),`customer_orders/${orderId}/payment_instructions/gcash`))).data();
  assert.equal(instructions.mobileNumber,settings.mobileNumber);
  const before = (await getDoc(doc(client('owner'),'products','rice'))).data();
  await call('owner','saveProduct',{id:'rice',product:{...before,price:999}});
  await assert.rejects(call('owner','confirmGcashPayment',{orderId,proofId:'proof-approve'}));
  const responses = await Promise.all([call('owner','confirmGcashPayment',{orderId,proofId:'proof-approve',paymentReceived:true},'approval-a'),
    call('owner','confirmGcashPayment',{orderId,proofId:'proof-approve',paymentReceived:true},'approval-b')]);
  assert.equal(responses[0].data.id,responses[1].data.id);
  const receiptId = responses[0].data.id;
  const receipt = (await getDoc(doc(client('customer'),'receipts',receiptId))).data();
  assert.equal(receipt.total,originalTotal);
  assert.equal(receipt.verifiedBy,users.owner.uid);
  assert.equal(receipt.verifiedByName,'Verified owner');
  assert.equal(receipt.paymentStatus,'paid');
  assert.equal('unitCost' in receipt.items[0],false);
  assert.deepEqual(receipt,(await getDoc(doc(client('owner'),'receipts',receiptId))).data());
  assert.equal((await getDoc(doc(client('owner'),'products','rice'))).data().stock,before.stock-1);
  await assertFails(updateDoc(doc(client('owner'),'receipts',receiptId),{total:0}));
  await assertFails(getDoc(doc(client('otherCustomer'),'receipts',receiptId)));
  await call('owner','publish',{collection:'sales'});
  assert.deepEqual(receipt,(await getDoc(doc(client('customer'),'receipts',receiptId))).data());
  const notifications = await getDocs(collection(client('customer'),`users/${users.customer.uid}/notifications`));
  const paid = notifications.docs.filter(d => d.data().orderId === orderId);
  assert.equal(paid.length,1);
  await assertFails(getDocs(collection(client('otherCustomer'),`users/${users.customer.uid}/notifications`)));
  await call('customer','markNotificationRead',{notificationId:paid[0].id});
  await assert.rejects(call('customer','submitGcashPayment',{orderId,paymentReference:'3234567890123',imageBase64:testImage}));
  await assert.rejects(call('owner','advanceOrder',{orderId,nextStatus:'completed'}));
  for (const nextStatus of ['processing','ready','completed']) await call('owner','advanceOrder',{orderId,nextStatus});
  const final = (await getDoc(doc(client('customer'),'customer_orders',orderId))).data();
  assert.equal(final.paymentStatus,'paid'); assert.equal(final.orderStatus,'completed');
});
test('cash orders retain their existing collection flow', async () => {
  const created = await call('customer','createOrder',{
    items:[{productId:'rice',quantity:1}], deliveryMode:'Pickup',
    paymentMethod:'Cash', customerName:'Cash customer'
  });
  const orderId = created.data.id;
  await assert.rejects(call('cashier','confirmOrder',{orderId}));
  assert.equal((await getDoc(doc(client('customer'),'customer_orders',orderId))).data().status,'pending');
  await assert.rejects(call('cashier','confirmOrder',{orderId,paymentVerified:true}));
  await assertSucceeds(approveCashOrder('owner', orderId));
  await call('cashier','confirmOrder',{orderId,paymentVerified:true});
  assert.equal((await getDoc(doc(client('customer'),'customer_orders',orderId))).data().status,'confirmed');
});

test('seeding is repeatable and backfill does not publish costs', async () => {
  const payload = {products:[{id:'demo-test',name:'Sample',description:'A seed bag used only in the emulator test.',category:'Seeds',unit:'bag',price:100,cost:60,stock:3,reorderLevel:1}],expenses:[]};
  assert.equal((await call('owner','seed',payload)).data.count,1);
  await call('owner','adjustStock',{id:'demo-test',delta:-1,reason:'Test deduction'});
  assert.equal((await call('owner','seed',payload)).data.count,0);
  assert.equal((await getDoc(doc(client('owner'),'products','demo-test'))).data().stock,2);
  await call('owner','publish',{collection:'products'});
  const catalog = await getDoc(doc(client('customer'),'catalog','demo-test'));
  assert.equal(catalog.data().stock,2);
  assert.equal('cost' in catalog.data(),false);
  await assert.rejects(call('customer','publish',{collection:'products'}));
});

test('free-plan GCash requires an owner QR and records private payment evidence', async () => {
  const uid = users.customer.uid;
  const db = client('customer');
  const qr = role => doc(client(role), 'store_settings', 'gcash');
  const fields = {ownerId: users.owner.uid, updatedBy: users.owner.uid, updatedAt: serverTimestamp()};
  const items = Array.from({length: 2}, (_, i) => ({
    productId: 'free-gcash-' + i, name: 'Test item ' + i, unit: 'pcs',
    quantity: 1, price: 10, subtotal: 10,
  }));
  await env.withSecurityRulesDisabled(async context => {
    for (const item of items) {
      await setDoc(doc(context.firestore(), 'products', item.productId),
        {name: item.name, unit: item.unit, price: 10, stock: 3, active: true});
    }
  });
  const ref = suffix => doc(db, 'customer_orders', uid + '_' + suffix);
  const order = {
    customerId: uid, customerName: 'Farmer', customerEmail: '', address: '', items,
    total: 20, deliveryMode: 'Pickup', paymentMethod: 'GCash', paymentReference: '',
    paymentStatus: 'pending', orderStatus: 'pending_payment', status: 'pending',
    businessOwnerId: users.owner.uid, businessName: settings.businessName,
    ownerName: settings.ownerName, accountName: settings.accountName,
    receivingAccount: settings.mobileNumber, storeClosedAtOrder: false, scheduleMessage: '',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  };
  function place(target) {
    const batch = writeBatch(db);
    batch.set(target, order);
    batch.set(doc(target, 'payment_instructions', 'gcash'), {
      imageBase64: testImage, accountName: settings.accountName,
      mobileNumber: settings.mobileNumber, total: 20,
    });
    return batch.commit();
  }
  await assertFails(setDoc(qr('customer'), {...settings, ...fields}));
  await assertFails(setDoc(qr('owner'), {...settings, ...fields, imageBase64: ''}));
  await assertSucceeds(setDoc(qr('owner'), {...settings, ...fields, enabled: false}));
  await assertFails(place(ref('gcash-disabled')));
  await assertSucceeds(setDoc(qr('owner'), {...settings, ...fields}));
  const target = ref('gcash-order');
  const second = ref('gcash-second');
  await assertSucceeds(place(target));
  await assertSucceeds(place(second));
  const reference = '009988776655';
  const claim = createHash('sha256').update(settings.mobileNumber + ':' + reference).digest('hex');
  function submit(target, amount) {
    const batch = writeBatch(db);
    batch.set(doc(db, 'gcash_references', claim), {
      orderId: target.id, receivingAccount: settings.mobileNumber,
      paymentReference: reference, createdAt: serverTimestamp(),
    });
    batch.set(doc(target, 'payment_proofs', 'proof'), {
      amount, imageBase64: testImage, paymentReference: reference,
      submittedBy: uid, submittedAt: serverTimestamp(), status: 'pending_verification',
    });
    batch.update(target, {paymentReference: reference, reportedPaymentAmount: amount,
      proofId: 'proof', rejectionReason: '', paymentStatus: 'pending_verification',
      orderStatus: 'awaiting_payment_verification', submittedAt: serverTimestamp(),
      updatedAt: serverTimestamp()});
    return batch.commit();
  }
  await assertFails(submit(target, 19));
  await assertSucceeds(submit(target, 20));
  await assertFails(submit(second, 20));
  const proof = doc(client('owner'), target.path, 'payment_proofs', 'proof');
  assert.equal((await getDoc(proof)).data().amount, 20);
  assert.equal((await getDoc(target)).data().paymentStatus, 'pending_verification');
  await assertFails(getDoc(doc(client('cashier'), proof.path)));
});
