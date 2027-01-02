useForm('TGreetingForm');

test('the form is made as the program says', () => {
  Check.Equal('Kim', lblName.Caption);
});

test('a form that frees itself leaves an error, not a crash', () => {
  const isGone = () => { try { return form.Caption === undefined; } catch (e) { return true; } };
  Check.IsFalse(isGone());
  form.close();
  Eventually(isGone);
  Check.Raises(() => { lblName.Caption = 'Lee'; });
});
