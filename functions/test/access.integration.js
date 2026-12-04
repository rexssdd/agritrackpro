const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {initializeTestEnvironment, assertFails, assertSucceeds} = require('@firebase/rules-unit-testing');
const {doc, getDoc, setDoc, updateDoc, collection, query, where, getDocs, serverTimestamp} = require('firebase/firestore');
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
test('payments, role restrictions, negative stock and adjustment audit are enforced', async () => {
  const payload = {items:[{productId:'rice',quantity:1}],method:'GCash',amountPaid:100};
  await assert.rejects(call('cashier','checkout',payload));
  await assert.rejects(call('inventory','checkout',{...payload,method:'Cash'}));
  await assert.rejects(call('customer','adjustStock',{id:'rice',delta:1,reason:'Forged'}));
  await assert.rejects(call('inventory','adjustStock',{id:'rice',delta:-999,reason:'Invalid'}));
  await call('inventory','adjustStock',{id:'rice',delta:5,reason:'Restock'});
  const product = await getDoc(doc(client('owner'),'products','rice'));
  assert.equal(product.data().stock, 13);
  const movements = await getDocs(collection(client('inventory'),'stock_movements'));
  assert.equal(movements.size, 2);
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
