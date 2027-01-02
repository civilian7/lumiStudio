useForm('TOrderForm');

let runs = 0;

test('the quantity is added up', () => {
  runs++;
  edtQty.Text = '3';
  btnAdd.click();
  Check.Equal('3,000', lblSum.Caption);
  btnAdd.click();
  Check.Equal('6,000', lblSum.Caption);
});

test('each test has a form and variables of its own', () => {
  runs++;
  Check.Equal(1, runs);
  Check.Equal('0', lblSum.Caption);
  Check.IsTrue(form.Visible);
  Check.Equal('Order', form.Caption);
});

test('what comes a moment later is waited for', () => {
  btnSave.click();
  Check.Equal('saving', lblState.Caption);
  Eventually(() => lblState.Caption === 'saved');
});

test('an exception of the form is one of the script', () => {
  edtQty.Text = 'three';
  Check.Raises(() => btnAdd.click(), 'three');
  Check.Equal('0', lblSum.Caption);
});

test('a form that is closed while the script runs', () => {
  form.close();
  Eventually(() => !form.Visible);
});

test('the other checks', () => {
  Check.NotEqual('3', 3);
  Check.Near(0.3, 0.1 + 0.2, 1e-9);
  Check.Contains('der', form.Caption);
  Check.Equal([1, { a: 'b' }], [1, { a: 'b' }]);
  Check.NotEqual([1, 2], [1, 3]);
  Check.Equal(NaN, NaN);
});

test('한글 이름', () => {
  lblState.Caption = '저장함';
  Check.Equal('저장함', lblState.Caption);
});
