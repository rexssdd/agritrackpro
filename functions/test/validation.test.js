const {test} = require('node:test');
const assert = require('node:assert/strict');
const v = require('../validation');
const {orderSchedule} = require('../manual_payments');
const product = {name: 'Rice', price: 1.1, cost: 0.7, stock: 10, active: true, unit: 'bag'};

test('after-hours orders use the next future opening in Philippine time', () => {
  const hours = {specialDates: {'2026-12-12': {closed: true}}};
  assert.equal(orderSchedule(hours, Date.UTC(2026, 11, 11, 8, 59)).closed, false);
  const result = orderSchedule(hours, Date.UTC(2026, 11, 11, 9));
  assert.equal(result.closed, true);
  assert.equal(result.availableAt.toISOString(), '2026-12-13T00:00:00.000Z');
  assert.match(result.scheduleMessage, /2026-12-13 08:00 \(Philippine time\)/);
  assert.equal(orderSchedule({enabled: false}, Date.UTC(2026, 11, 11, 9)).availableAt, null);
});

test('checkout uses trusted prices and integer cents', () => {
  const sale = v.saleLines([{productId: 'rice', quantity: 3, price: 0}], [product]);
  assert.equal(sale.total, 3.3);
  assert.equal(sale.cost, 2.1);
});
test('checkout rejects insufficient stock, duplicate lines and invalid quantities', () => {
  for (const quantity of [0, -1, 1.5, NaN, 11]) {
    assert.throws(() => v.saleLines([{productId: 'rice', quantity}], [product]));
  }
  assert.throws(() => v.saleLines([{productId: 'rice', quantity: 1}, {productId: 'rice', quantity: 1}], [product, product]));
  assert.throws(() => v.saleLines([{productId: 'rice', quantity: 1}], [{...product, active: false}]));
  assert.throws(() => v.saleLines([{productId: 'rice', quantity: 1}], [undefined]));
});
test('catalog projection contains only approved customer fields', () => {
  const visible = v.catalog({...product, supplierCost: 500, profit: 50, internalNote: 'secret'});
  assert.equal(visible.price, 1.1);
  for (const key of ['cost', 'supplierCost', 'profit', 'internalNote']) assert.equal(key in visible, false);
});
test('nonfinite monetary values and oversized images are rejected', () => {
  for (const amount of [NaN, Infinity, -1, '10']) assert.throws(() => v.money(amount));
  assert.throws(() => v.product({...product, category: 'Seeds', description: '', reorderLevel: 1, imageBase64: 'a'.repeat(163841)}));
});

test('cart totals reject unsafe arithmetic and unsupported amounts', () => {
  assert.throws(() => v.saleLines([{productId:'rice',quantity:2}],
    [{...product, price:1e9, stock:2}]), /supported limit/);
  assert.throws(() => v.saleLines([{productId:'rice',quantity:1e7}],
    [{...product, price:1, cost:1e9, stock:1e7}]), /supported limit/);
});

test('active products require a description and publish it to the catalog', () => {
  const input = {...product, category:'Seeds', reorderLevel:1};
  for (const description of [undefined, '', '   ', 'x'.repeat(2001)]) {
    assert.throws(() => v.product({...input, description}));
  }
  const saved = v.product({...input, description:'  Rice seeds supplied in bags for planting.  '});
  assert.equal(saved.description,'Rice seeds supplied in bags for planting.');
  assert.equal(v.catalog(saved).description,saved.description);
  // Old records without descriptions can still be archived.
  assert.equal(v.product({...input, active:false}).description,'');
});

test('Cloudinary product URLs are validated and published, and can be cleared', () => {
  const input = {...product, category: 'Seeds', description: 'Rice seeds', reorderLevel: 1};
  const imageUrl = 'https://res.cloudinary.com/agritrack/image/upload/seeds.png';
  const saved = v.product({...input, imageUrl});
  assert.equal(saved.imageUrl, imageUrl);
  assert.equal(v.catalog(saved).imageUrl, imageUrl);

  const cleared = v.product({...saved, imageUrl: '', imageBase64: ''});
  assert.equal(v.catalog(cleared).imageUrl, '');
  assert.equal(v.catalog(cleared).imageBase64, '');

  for (const url of ['http://res.cloudinary.com/image.png', 'https://example.com/image.png']) {
    assert.throws(() => v.product({...input, imageUrl: url}), /Invalid product image URL/);
  }
});
