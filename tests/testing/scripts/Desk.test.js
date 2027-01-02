useForm('TDeskForm');

test('a message box is answered', () => {
  Modal.Answer('Delete the order?', 'yes');
  btnDelete.click();
  Check.Equal('deleted', lblState.Caption);
  Modal.Answer('Delete', 'no');
  btnDelete.click();
  Check.Equal('kept', lblState.Caption);
});

test('a form is filled in', () => {
  Modal.Answer('TCustomerDialog', dialog => {
    Check.Equal('Customer', dialog.Caption);
    dialog.edtName.Text = 'Kim';
    dialog.btnOk.click();
  });
  btnCustomer.click();
  Check.Equal('Kim', lblState.Caption);
});

test('a form inside the window', () => {
  Modal.Answer('TCustomerDialog', dialog => { dialog.edtName.Text = 'Park'; dialog.btnOk.click(); });
  btnInside.click();
  Check.Equal('Park', lblState.Caption);
});

test('a window over a window', () => {
  Modal.Answer('Customer', dialog => { dialog.edtName.Text = 'Kim'; dialog.btnCancel.click(); });
  Modal.Answer('Discard Kim?', 'yes');
  btnCustomer.click();
  Check.Equal('cancelled', lblState.Caption);
});

test('an input box, a file, a box of Windows, a part of the form', () => {
  Modal.Answer('New name', 'ok');
  btnName.click();
  Check.Equal('Lee', lblState.Caption);
  Modal.Answer('New name', 'cancel');
  btnName.click();
  Check.Equal('not renamed', lblState.Caption);
  Modal.AnswerFile(['C:\\a.csv', 'C:\\b.csv']);
  btnOpen.click();
  Check.Equal('C:\\a.csv of 2', lblState.Caption);
  Modal.AnswerFile('');
  btnOpen.click();
  Check.Equal('no file', lblState.Caption);
  Modal.Answer('Try again?', 'retry');
  btnBox.click();
  Check.Equal('again', lblState.Caption);
  Modal.Answer('TInlineDialog', 'ok');
  btnInline.click();
  Check.Equal('inline 1', lblState.Caption);
});

test('one that a timer opens', () => {
  Modal.Answer('Delete the order?', 'yes');
  btnLate.click();
  Eventually(() => lblState.Caption === 'deleted');
});
