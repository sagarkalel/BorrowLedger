// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get comment_app_info => '========== App Information ==========';

  @override
  String get appName => 'HisaabMate';

  @override
  String get appSlogan => 'Track • Split • Settle';

  @override
  String get comment_common => '========== Common ==========';

  @override
  String get add => 'Add';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get update => 'Update';

  @override
  String get confirm => 'Confirm';

  @override
  String get close => 'Close';

  @override
  String get done => 'Done';

  @override
  String get proceed => 'Proceed';

  @override
  String get retry => 'Retry';

  @override
  String get gotIt => 'Got It';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get ok => 'OK';

  @override
  String get back => 'Back';

  @override
  String get next => 'Next';

  @override
  String get search => 'Search';

  @override
  String get filter => 'Filter';

  @override
  String get sort => 'Sort';

  @override
  String get share => 'Share';

  @override
  String get export => 'Export';

  @override
  String get import => 'Import';

  @override
  String get language => 'Language';

  @override
  String get suggestions => 'Suggestions';

  @override
  String get tapToUse => 'Tap to use';

  @override
  String get unknown => 'Unknown';

  @override
  String get you => 'You';

  @override
  String get youWillGet => 'You\'ll Get';

  @override
  String get youWillGive => 'You\'ll Give';

  @override
  String get toReceive => 'To receive';

  @override
  String get toPay => 'To pay';

  @override
  String get payable => 'Payable';

  @override
  String get receivable => 'Receivable';

  @override
  String get direction => 'Direction';

  @override
  String get youPaid => 'You Paid';

  @override
  String get required => 'Required';

  @override
  String get invalid => 'Invalid';

  @override
  String get added => 'Added';

  @override
  String get ledger => 'Ledger';

  @override
  String get na => 'N/A';

  @override
  String get collectionProgress => 'Collection Progress';

  @override
  String get contactFallback => 'Contact';

  @override
  String get balance => 'Balance';

  @override
  String get comment_navigation => '========== Navigation ==========';

  @override
  String get home => 'Home';

  @override
  String get people => 'People';

  @override
  String get borrowLend => 'Borrow/Lend';

  @override
  String get splits => 'Group Expenses';

  @override
  String get myExpenses => 'My Expenses';

  @override
  String get expenses => 'Expenses';

  @override
  String get settings => 'Settings';

  @override
  String get moneyTracker => 'Money Tracker';

  @override
  String get comment_transactions => '========== Transactions ==========';

  @override
  String get transaction => 'Transaction';

  @override
  String get transactions => 'Transactions';

  @override
  String get addTransaction => 'Add Transaction';

  @override
  String get editTransaction => 'Edit Transaction';

  @override
  String get deleteTransaction => 'Delete Transaction';

  @override
  String get transactionDetails => 'Transaction Details';

  @override
  String get transactionDeleted => 'Transaction deleted';

  @override
  String get allTransactions => 'All transactions';

  @override
  String get recentTransactions => 'Recent Transactions';

  @override
  String get addNewTransaction => 'What do you want to add?';

  @override
  String get saveTransaction => 'Save Transaction';

  @override
  String get updateTransaction => 'Update Transaction';

  @override
  String get transactionDate => 'Transaction Date';

  @override
  String get transactionHistory => 'Transaction History';

  @override
  String get comment_transaction_types =>
      '========== Transaction Types ==========';

  @override
  String get youGave => 'You Gave';

  @override
  String get youGot => 'You Got';

  @override
  String get youGaveMoney => 'You Gave Money';

  @override
  String get youGotMoney => 'You Got Money';

  @override
  String get youGaveOnUdhari => 'You Gave on Udhari';

  @override
  String get youTookOnUdhari => 'You Took on Udhari';

  @override
  String get youTook => 'You Took';

  @override
  String get lend => 'Lend';

  @override
  String get borrow => 'Borrow';

  @override
  String get lending => 'Lending';

  @override
  String get borrowing => 'Borrowing';

  @override
  String get youGaveMoneyDesc => 'You gave money';

  @override
  String get youGotMoneyDesc => 'You got money';

  @override
  String get youGaveOnUdhariDesc => 'You gave on udhari';

  @override
  String get youTookOnUdhariDesc => 'You took on udhari';

  @override
  String get theyOweYou => 'They owe you';

  @override
  String get youOweThem => 'You owe them';

  @override
  String get theyNeedToPayForItems => 'They need to pay for items/service';

  @override
  String get youNeedToPayForItems => 'You need to pay for items/service';

  @override
  String get whoNeedsToPayYou => 'Who Needs to Pay You';

  @override
  String get moneyTransaction => 'Money Transaction';

  @override
  String get moneyTransactionDescription => 'Direct money given or received';

  @override
  String get moneyTransactionOnePersonDescription =>
      'Direct money given or received with one person';

  @override
  String get udhariItemCredit => 'Udhari';

  @override
  String get udhariItemCreditDescription =>
      'Items or services bought or sold on credit.';

  @override
  String get sharedSpend => 'Expense with Someone';

  @override
  String get sharedSpendDescription =>
      'You paid for them or they paid for you.';

  @override
  String get onBehalf => 'On behalf';

  @override
  String get sharedCost => 'Shared cost';

  @override
  String get expenseWithSomeoneFormDescription =>
      'Record a payment made for you or by you.';

  @override
  String get weSharedTheCost => 'We shared the cost';

  @override
  String get weSharedTheCostDescription =>
      'Show the total bill and each person’s share.';

  @override
  String get iPaidForThem => 'I paid for them';

  @override
  String personPaidForMe(Object personName) {
    return '$personName paid for me';
  }

  @override
  String get whoPaid => 'Who paid?';

  @override
  String get udhariDirection => 'Udhari direction';

  @override
  String get moneyDirection => 'Money direction';

  @override
  String get iPaid => 'I paid';

  @override
  String get iGaveItem => 'I gave item';

  @override
  String get iGave => 'I gave';

  @override
  String get iTookItem => 'I took item';

  @override
  String get iGot => 'I got';

  @override
  String get youPaidLabel => 'You paid';

  @override
  String personPaid(Object personName) {
    return '$personName paid';
  }

  @override
  String youPaidForPerson(Object personName) {
    return 'You paid for $personName';
  }

  @override
  String paidForPerson(Object personName) {
    return 'Paid for $personName';
  }

  @override
  String personPaidForYou(Object personName) {
    return '$personName paid for you';
  }

  @override
  String ownerPaidForPerson(Object ownerName, Object personName) {
    return '$ownerName paid for $personName';
  }

  @override
  String personPays(Object personName) {
    return '$personName pays';
  }

  @override
  String paysPerson(Object personName) {
    return 'Pays $personName';
  }

  @override
  String get comment_categories => '========== Categories ==========';

  @override
  String get cash => 'Cash';

  @override
  String get udhari => 'Udhari';

  @override
  String get cashMoney => '💵 Cash Money';

  @override
  String get udhariItemsServices => '📦 Udhari (Items/Services)';

  @override
  String get directCashLent => 'Direct cash lent to someone';

  @override
  String get directCashBorrowed => 'Direct cash borrowed from someone';

  @override
  String get soldItemsOnCredit => 'Sold items/service on credit';

  @override
  String get boughtItemsOnCredit => 'Bought items/service on credit';

  @override
  String get cashAndUdhari => 'Cash & Udhari';

  @override
  String get groupSplit => 'Group Expense';

  @override
  String get groupSplitDescription => 'Split one expense with multiple people.';

  @override
  String get comment_amounts => '========== Amounts ==========';

  @override
  String get amount => 'Amount';

  @override
  String get type => 'Type';

  @override
  String get amountRequired => 'Amount *';

  @override
  String get amountSpent => 'Amount Spent';

  @override
  String get totalAmount => 'Total Amount';

  @override
  String get totalAmountRequired => 'Total Amount *';

  @override
  String get paidByUser => 'Paid by User';

  @override
  String get paidByYou => 'Paid by You';

  @override
  String get paymentContext => 'Payment context';

  @override
  String get youPaidRequired => 'You Paid *';

  @override
  String get shareAmount => 'Share Amount';

  @override
  String get amountMustBeGreaterThanZero => 'Amount must be greater than 0';

  @override
  String get mustBeGreaterThanZero => 'Must be > 0';

  @override
  String get pleaseEnterAmount => 'Please enter amount';

  @override
  String get pleaseEnterValidAmount => 'Please enter valid amount';

  @override
  String get enterAmount => 'Enter amount';

  @override
  String get cannotBeNegative => 'Cannot be negative';

  @override
  String get exceedsTotal => 'Exceeds total';

  @override
  String get amountCanNotExceed => 'Amount cannot exceed';

  @override
  String get netBalance => 'Net Balance';

  @override
  String get totalPending => 'Total Pending';

  @override
  String get purposeRequired => 'Purpose *';

  @override
  String get purposeHint => 'Dinner, petrol, shopping...';

  @override
  String get whatWasItForRequired => 'What was it for? *';

  @override
  String get whatWasItForHint => 'Lunch, a mall item, mess...';

  @override
  String get pleaseEnterPurpose => 'Please enter purpose';

  @override
  String get totalBill => 'Total bill';

  @override
  String get totalBillAmountRequired => 'Total bill amount *';

  @override
  String get totalBillAmountOptional => 'Total bill amount (Optional)';

  @override
  String get enterFullBillAmount => 'Enter full bill amount';

  @override
  String get totalBillRequiredMessage => 'Please enter the total bill amount.';

  @override
  String get sharedCostRequiresBothShares =>
      'A shared cost must include a share for both people.';

  @override
  String get contactShareBecomesHalf => 'Contact share becomes half of total';

  @override
  String get yourShareBecomesHalf =>
      'Your share becomes half when total is entered';

  @override
  String personShare(Object personName) {
    return '$personName share';
  }

  @override
  String personShareRequired(Object personName) {
    return '$personName share *';
  }

  @override
  String get myShareRequired => 'My share *';

  @override
  String amountPersonShouldPay(Object personName) {
    return 'Amount $personName should pay';
  }

  @override
  String get amountPaidForThemRequired => 'Amount paid for them *';

  @override
  String get amountPaidForYouRequired => 'Amount paid for you *';

  @override
  String amountPaidForThemHint(Object personName) {
    return 'What $personName owes you';
  }

  @override
  String amountPaidForYouHint(Object personName) {
    return 'What you owe $personName';
  }

  @override
  String get amountYouShouldPay => 'Amount you should pay';

  @override
  String get shareCannotExceedTotalBill => 'Share cannot exceed total bill';

  @override
  String get comment_contacts => '========== Contacts ==========';

  @override
  String get contact => 'Contact';

  @override
  String get contacts => 'Contacts';

  @override
  String get contactName => 'Contact Name';

  @override
  String get contactNameRequired => 'Contact Name *';

  @override
  String get addContact => 'Add Contact';

  @override
  String get editContact => 'Edit Contact';

  @override
  String get contactUpdated => 'Contact updated';

  @override
  String get failedToUpdateContact => 'Failed to update contact';

  @override
  String get reviewContact => 'Review Contact';

  @override
  String get selectContact => 'Select Contact';

  @override
  String get selectContactRequired => 'Select Contact *';

  @override
  String get pickFromContacts => 'Pick from Contacts';

  @override
  String get createNewContact => 'Create New Contact';

  @override
  String get reviewAndEditContactDetails =>
      'Review and edit contact details before adding';

  @override
  String get editSavedContactDetails => 'Edit the saved contact details';

  @override
  String get contactDetails => 'Contact Details';

  @override
  String get pleaseSelectContact => 'Please select a contact';

  @override
  String get pleaseSelectContactFromPhone =>
      'Please select a contact from your phone';

  @override
  String get noContactsFound => 'No contacts found';

  @override
  String get noContactsYet => 'No contacts yet';

  @override
  String get noContactsAvailableInPhone =>
      'No contacts available in your phone';

  @override
  String get searchContacts => 'Search contacts...';

  @override
  String get searchContactsByNameOrPhone =>
      'Search contacts by name or phone...';

  @override
  String get searchTransactionsByNameOrPhone =>
      'Search transactions by name or phone...';

  @override
  String get allContacts => 'All Contacts';

  @override
  String get noMatchingContacts => 'No matching contacts';

  @override
  String get noSettledContacts => 'No settled contacts';

  @override
  String get noPendingContacts => 'No pending contacts';

  @override
  String get noContactsWithZeroBalance => 'No contacts with zero balance found';

  @override
  String get noContactsWithPendingBalance =>
      'No contacts with pending balance found';

  @override
  String get contactMustHavePhoneNumber => 'Contact must have a phone number';

  @override
  String get thisContactIsAlreadyAdded => 'This contact is already added';

  @override
  String get phoneAlreadySavedTitle => 'Phone already saved';

  @override
  String phoneAlreadySavedMessage(Object contactName) {
    return 'This number is already saved as $contactName. Use that contact for this group expense?';
  }

  @override
  String get useExistingContact => 'Use Existing';

  @override
  String get contactsAlreadyAddedMarked =>
      'Contacts already added are marked with a checkmark';

  @override
  String get contactsPermissionRequired => 'Contacts permission is required';

  @override
  String get checkingExistingContacts => 'Checking existing contacts...';

  @override
  String get comment_contact_fields => '========== Contact Fields ==========';

  @override
  String get name => 'Name';

  @override
  String get phone => 'Phone';

  @override
  String get phoneNumber => 'Phone Number';

  @override
  String get phoneNumbersSmall => 'phone numbers';

  @override
  String get phoneNumberOptional => 'Phone Number (Optional)';

  @override
  String get upiIdOptional => 'UPI ID (Optional)';

  @override
  String get upiId => 'UPI ID';

  @override
  String get enterUpiId => 'name@bank';

  @override
  String get invalidUpiId => 'Enter a valid UPI ID';

  @override
  String get email => 'Email';

  @override
  String get emailOptional => 'Email (Optional)';

  @override
  String get enterContactName => 'Enter contact name';

  @override
  String get enterName => 'Enter name';

  @override
  String get enterPhoneNumber => 'Enter phone number';

  @override
  String get enterEmailAddress => 'Enter email address';

  @override
  String get pleaseEnterName => 'Please enter a name';

  @override
  String get pleaseEnterContactName => 'Please enter contact name';

  @override
  String get pleaseEnterPhoneNumber => 'Please enter a phone number';

  @override
  String get pleaseEnterValidEmail => 'Please enter a valid email';

  @override
  String get phoneContacts => 'Phone Contacts';

  @override
  String get manualEntry => 'Manual Entry';

  @override
  String get startTrackingYourMoneyWith => 'Start tracking your money with';

  @override
  String get comment_dates => '========== Dates ==========';

  @override
  String get date => 'Date';

  @override
  String get dateRequired => 'Date *';

  @override
  String get time => 'Time';

  @override
  String get createdAt => 'Created At';

  @override
  String get updatedAt => 'Updated At';

  @override
  String get expectedDate => 'Expected Date';

  @override
  String get expectedReturn => 'Expected Return';

  @override
  String get expectedReturnDateOptional => 'Expected Return Date (Optional)';

  @override
  String get selectDate => 'Select Date';

  @override
  String get selectExpectedDate => 'Select Expected Date';

  @override
  String get selectExpectedReturnDate => 'Select Expected Return Date';

  @override
  String get tapToSet => 'Tap to set';

  @override
  String get clearDate => 'Clear date';

  @override
  String get comment_descriptions => '========== Descriptions ==========';

  @override
  String get description => 'Description';

  @override
  String get descriptionOptional => 'Description (Optional)';

  @override
  String get addDescription => 'Add Description';

  @override
  String get whatDidYouSpendOn => 'What did you spend on?';

  @override
  String get whatWasThisExpenseFor => 'What was this expense for?';

  @override
  String get addNotesOptional => 'Add notes (optional)';

  @override
  String get addNoteAboutTransaction => 'Add a note about this transaction';

  @override
  String get addDetailsAboutItems => 'Add details about the items or service';

  @override
  String get enterDescription => 'Enter description';

  @override
  String get comment_expenses => '========== Expenses ==========';

  @override
  String get expense => 'Expense';

  @override
  String get addExpense => 'Add Expense';

  @override
  String get editExpense => 'Edit Expense';

  @override
  String get deleteExpense => 'Delete Expense';

  @override
  String get saveExpense => 'Save Expense';

  @override
  String get updateExpense => 'Update Expense';

  @override
  String get personalExpense => 'Personal Expense';

  @override
  String get trackYourSpending => 'Track something you paid for yourself.';

  @override
  String get expenseDeleted => 'Expense deleted';

  @override
  String get noExpensesYet => 'No expenses yet';

  @override
  String get startTrackingExpenses =>
      'Start tracking your personal expenses to better manage your finances';

  @override
  String get comment_expense_categories =>
      '========== Expense Categories ==========';

  @override
  String get category => 'Category';

  @override
  String get foodDining => 'Food & Dining';

  @override
  String get transportation => 'Transportation';

  @override
  String get shopping => 'Shopping';

  @override
  String get entertainment => 'Entertainment';

  @override
  String get billsUtilities => 'Bills & Utilities';

  @override
  String get healthcare => 'Healthcare';

  @override
  String get education => 'Education';

  @override
  String get travel => 'Travel';

  @override
  String get groceries => 'Groceries';

  @override
  String get others => 'Others';

  @override
  String get chooseRightCategory =>
      'Choose the right category to track your spending better!';

  @override
  String get comment_splits => '========== Splits ==========';

  @override
  String get split => 'Group Expense';

  @override
  String get splitExpense => 'Group Expense';

  @override
  String get splitExpenses => 'Group Expenses';

  @override
  String get addSplit => 'Add Group Expense';

  @override
  String get editSplit => 'Edit Group Expense';

  @override
  String get editSplitExpense => 'Edit Group Expense';

  @override
  String get deleteSplit => 'Delete Group Expense';

  @override
  String get deleteSplitExpense => 'Delete Group Expense';

  @override
  String get splitDetails => 'Group Expense Details';

  @override
  String get splitDeleted => 'Group Expense deleted';

  @override
  String get splitExpenseDeleted => 'Group Expense deleted';

  @override
  String get splitMarkedAsSettled => 'Group Expense marked as settled';

  @override
  String get splitNotFound => 'Group Expense not found';

  @override
  String get noSplitsYet => 'No group expenses yet';

  @override
  String get noSplitExpensesYet => 'No group expenses yet';

  @override
  String get noMoreSplits => 'No more group expenses';

  @override
  String get noSplitsFound => 'No group expenses found';

  @override
  String get startSplittingExpenses =>
      'Start tracking group expenses with friends and family';

  @override
  String get startSplittingExpensesWithFriends =>
      'Start tracking group expenses with friends';

  @override
  String get shareCostsWithFriends => 'Share costs with friends';

  @override
  String get addParticipants => 'Add Participants';

  @override
  String addSelectedPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count people',
      one: 'Add 1 person',
    );
    return '$_temp0';
  }

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get addOrClearSelectedPeopleFirst =>
      'Add or clear selected people before switching sources.';

  @override
  String get participants => 'Participants';

  @override
  String get selectParticipants => 'Select Participants';

  @override
  String get participantsMustBeSelected =>
      'Please select at least one participant';

  @override
  String get noParticipantsAdded => 'No participants added yet';

  @override
  String get addAtLeastOnePerson => 'Add at least one person to include';

  @override
  String get totalParticipantShares => 'Total participant shares';

  @override
  String get recentSplits => 'Recent Group Expenses';

  @override
  String get searchSplits => 'Search group expenses...';

  @override
  String get createSplit => 'Create Group Expense';

  @override
  String get updateSplit => 'Update Group Expense';

  @override
  String get settleAnyway => 'Settle Anyway';

  @override
  String get settleSplit => 'Settle Group Expense';

  @override
  String get reviewAndSettleSplit => 'Review & Settle Group Expense';

  @override
  String get settleObligation => 'Settle';

  @override
  String settleRouteAmount(String amount) {
    return 'Settle $amount';
  }

  @override
  String get recordPartialPayment => 'Record partial payment';

  @override
  String get recordPayment => 'Record payment';

  @override
  String get settleAllRemainingTransfers => 'Settle all remaining transfers';

  @override
  String get confirmTransfer => 'Confirm transfer';

  @override
  String confirmFullTransfer(String amount) {
    return 'Record $amount as paid in full for this transfer?';
  }

  @override
  String get confirmAllTransfersActuallyPaid =>
      'This records every listed transfer as paid. Confirm only if each transfer has actually been settled.';

  @override
  String get settlementBalancesChanged =>
      'The remaining transfers changed. Refresh the expense and review them again.';

  @override
  String get partialPaymentAmountInvalid =>
      'Enter an amount greater than zero and no greater than the remaining amount.';

  @override
  String get notPaidYet => 'Not Paid Yet';

  @override
  String get pendingSettlements => 'Pending Settlements';

  @override
  String get partiallySettled => 'Partially Settled';

  @override
  String get settledOrNoAction => 'Settled / No Action';

  @override
  String get reviewPendingSettlements =>
      'Review pending settlements before closing this group expense.';

  @override
  String pendingSettlementsWillBeMarkedComplete(Object count) {
    return '$count pending settlement(s) will be marked complete.';
  }

  @override
  String get settlementsToClose => 'Settlements to close';

  @override
  String get settlementRoute => 'Settlement Route';

  @override
  String get optimizedRoute => 'Optimized';

  @override
  String get settleViaPerson => 'Via Person';

  @override
  String get routeThroughTrustedPerson =>
      'Route payments through a trusted person.';

  @override
  String get selectRoutePerson => 'Select route person';

  @override
  String get routePlanOnly =>
      'This only changes the suggested payment path. Mark people as paid after they actually settle.';

  @override
  String get settlementRouteCompleted =>
      'Settlement was completed using this route.';

  @override
  String get settlingWillCloseThesePayments =>
      'This will close these payments and remove generated group expense ledger entries.';

  @override
  String get allSettlementsAlreadyComplete =>
      'All settlements are already complete. Mark this group expense as settled?';

  @override
  String get yourShare => 'Your Share';

  @override
  String get paymentBreakdown => 'Payment Breakdown';

  @override
  String get addMore => 'Add More';

  @override
  String get markReceived => 'Mark Received';

  @override
  String get markAsReceived => 'Mark as Received';

  @override
  String get markPaid => 'Mark Paid';

  @override
  String get markAsPaid => 'Mark as Paid';

  @override
  String get alreadyPaid => 'Already Paid';

  @override
  String get amountPaid => 'Amount Paid';

  @override
  String get paidDuringBill => 'Paid during bill';

  @override
  String get remaining => 'Remaining';

  @override
  String get fullAmount => 'Full Amount';

  @override
  String get amountReceived => 'Amount Received';

  @override
  String get markPartial => 'Mark Partial';

  @override
  String get markFull => 'Mark Full';

  @override
  String get pendingPayments => 'Pending Payments';

  @override
  String settledAmountLeft(Object settledAmount, Object leftAmount) {
    return 'Settled $settledAmount • Left $leftAmount';
  }

  @override
  String personOwesCounterparty(
    Object personName,
    Object counterpartyName,
    Object amount,
  ) {
    return '$personName owes $counterpartyName $amount';
  }

  @override
  String personOwesYouShort(Object personName) {
    return '$personName owes you';
  }

  @override
  String owesCounterparty(Object counterpartyName, Object amount) {
    return 'Owes $counterpartyName $amount';
  }

  @override
  String youOwePerson(Object personName, Object amount) {
    return 'You owe $personName $amount';
  }

  @override
  String youOwePersonShort(Object personName) {
    return 'You owe $personName';
  }

  @override
  String get fullRemainingAmountWillBeMarkedAsReceived =>
      'The full remaining amount will be marked as received.';

  @override
  String get onlyEnteredAmountWillBeMarkedAsReceived =>
      'Only the entered amount will be marked as received.';

  @override
  String get fullRemainingAmountWillBeMarkedAsPaid =>
      'The full remaining amount will be marked as paid.';

  @override
  String get onlyEnteredAmountWillBeMarkedAsPaid =>
      'Only the entered amount will be marked as paid.';

  @override
  String get deleteSplitConfirmMessage =>
      'Are you sure you want to delete this group expense? This action cannot be undone.';

  @override
  String get doYouWantToMarkSettled =>
      'Do you still want to mark this as settled? This action cannot be undone.';

  @override
  String get allParticipantHasPaidTheirShareMarkAsSetteled =>
      'All participants have paid their share. Mark this group expense as settled?\n\nThis action cannot be undone.';

  @override
  String get amountYouPaidCannotExceedTotalAmount =>
      'Amount you paid cannot exceed total amount';

  @override
  String get comment_split_fields => '========== Split Fields ==========';

  @override
  String get title => 'Title';

  @override
  String get titleRequired => 'Title *';

  @override
  String get splitTitle => 'Group Expense Title';

  @override
  String get enterSplitTitle => 'Enter group expense title';

  @override
  String get egDinnerAtRestaurant => 'e.g., Dinner at Restaurant';

  @override
  String get pleaseEnterTitle => 'Please enter a title';

  @override
  String get totalCost => 'Total Cost';

  @override
  String get howMuchDidYouPay => 'How much did you pay?';

  @override
  String get enterTotalAmount => 'Enter total amount';

  @override
  String get enterYourShare => 'Enter your share';

  @override
  String get splitEqually => 'Split equally';

  @override
  String get splitByAmount => 'Split by Amount';

  @override
  String get splitMethod => 'Split Method';

  @override
  String get divideAmountEvenlyAmongAll => 'Divide amount evenly among all';

  @override
  String get splitBills => 'Bills in this group expense';

  @override
  String get splitBillsHelp =>
      'Add one or more bills that belong to this group expense';

  @override
  String get splitAmong => 'Split among';

  @override
  String get shareDetailsNotRecorded => 'Share details not recorded';

  @override
  String sharingPeople(Object names) {
    return 'Sharing: $names';
  }

  @override
  String removePersonFromGroup(Object name) {
    return 'Remove $name';
  }

  @override
  String removeBill(Object name) {
    return 'Remove bill $name';
  }

  @override
  String get reviewBillsFirst => 'Review bills first';

  @override
  String reviewBillsForPerson(Object name, Object bills) {
    return 'Update these bills before removing $name: $bills';
  }

  @override
  String get chooseBillSharer => 'Select at least one person for this bill';

  @override
  String get invalidBillShares => 'Enter valid shares with up to two decimals';

  @override
  String get billSharesMustMatch => 'Shares must add up to the bill amount';

  @override
  String personBillShare(Object name) {
    return '$name share';
  }

  @override
  String get saveGroupExpenseFailed => 'Could not save group expense';

  @override
  String get addBill => 'Add Bill';

  @override
  String get editBill => 'Edit Bill';

  @override
  String get billName => 'Bill Name';

  @override
  String get billNameRequired => 'Bill Name *';

  @override
  String get billNameHint => 'Hotel, dinner, fuel...';

  @override
  String get billAmount => 'Bill Amount';

  @override
  String get billAmountRequired => 'Bill Amount *';

  @override
  String get paidBy => 'Paid by';

  @override
  String paymentLeft(Object amount) {
    return 'Left $amount';
  }

  @override
  String paymentOverBy(Object amount) {
    return 'Over by $amount';
  }

  @override
  String get paidByMe => 'Paid by me';

  @override
  String get noBillsAdded => 'No bills added';

  @override
  String get addAtLeastOneBill =>
      'Add at least one bill or expense for this group expense';

  @override
  String get pleaseAddAtLeastOneBill => 'Please add at least one bill';

  @override
  String get billsTotal => 'Bills total';

  @override
  String get billSummary => 'Bill summary';

  @override
  String get itemsSubtotal => 'Items subtotal';

  @override
  String get addDiscount => 'Add discount';

  @override
  String get apply => 'Apply';

  @override
  String get selectPayer => 'Select payer';

  @override
  String get addGst => 'Add GST';

  @override
  String get removeDiscount => 'Remove discount';

  @override
  String get removeGst => 'Remove GST';

  @override
  String get receiptAdjustments => 'Receipt adjustments';

  @override
  String get receiptAdjustmentsHelp =>
      'Discount is shared based on each person\'s original items. GST is shared based on their amount after discount.';

  @override
  String get receiptItems => 'Items';

  @override
  String get shareCalculationTitle => 'Share calculation';

  @override
  String get finalShare => 'Final share';

  @override
  String get exportPeopleAndShares => 'People & shares';

  @override
  String get seeHowSharesCalculated => 'See how shares were calculated';

  @override
  String get hideShareCalculation => 'Hide share calculation';

  @override
  String get discountAmount => 'Discount';

  @override
  String get discountPercent => 'Discount %';

  @override
  String get gstAmount => 'GST amount';

  @override
  String get checkoutPayer => 'Paid at checkout by';

  @override
  String get oldGstBillReminder =>
      'If GST is already listed as a bill, remove that bill before entering GST here.';

  @override
  String paidTotalExceedsBills(Object amount) {
    return 'Paid total exceeds bills total by $amount';
  }

  @override
  String billAmountStillUnassigned(Object amount) {
    return '$amount still needs to be assigned as paid';
  }

  @override
  String get yourShareWillBeRemaining =>
      'Your share will be the remaining amount';

  @override
  String get comment_status => '========== Status ==========';

  @override
  String get status => 'Status';

  @override
  String get pending => 'Pending';

  @override
  String get paid => 'Paid';

  @override
  String get partial => 'Partial';

  @override
  String get settled => 'Settled';

  @override
  String get overdue => 'Overdue';

  @override
  String get paymentOverdue => 'This payment is overdue';

  @override
  String get synced => 'Synced';

  @override
  String get comment_statistics => '========== Statistics ==========';

  @override
  String get statistics => 'Statistics';

  @override
  String get yourDataOverview => 'Your Data Overview';

  @override
  String get totalTransactions => 'Total Transactions';

  @override
  String get totalExpenses => 'Total Expenses';

  @override
  String get totalSplits => 'Total Group Expenses';

  @override
  String get youOwe => 'You Owe';

  @override
  String get oweYou => 'Owe You';

  @override
  String get owesYou => 'Owes You';

  @override
  String get totalOwed => 'Total Owed';

  @override
  String get totalPaid => 'Total Paid';

  @override
  String get topCategory => 'Top Category';

  @override
  String get categories => 'Categories';

  @override
  String get overview => 'Overview';

  @override
  String get allExpenses => 'All Expenses';

  @override
  String get addYourFirstExpenseToSeeInsights =>
      'Add your first expense to see insights,\ncharts and spending analysis';

  @override
  String get spendingByCategory => 'Spending by Category';

  @override
  String get monthlyTrend => 'Monthly Trend';

  @override
  String get categoryBreakdown => 'Category Breakdown';

  @override
  String get searchExpenses => 'Search Expenses';

  @override
  String get noMatchingExpenses => 'No matching expenses';

  @override
  String get addFirstExpenseToStartTracking =>
      'Add your first expense to start tracking';

  @override
  String get comment_udhari => '========== Udhari Fields ==========';

  @override
  String get itemName => 'Item Name';

  @override
  String get itemServiceName => 'Item/Service Name';

  @override
  String get itemServiceNameRequired => 'Item/Service Name *';

  @override
  String get itemService => 'Item/Service';

  @override
  String get quantity => 'Quantity';

  @override
  String get quantityOptional => 'Quantity (Optional)';

  @override
  String get enterItemName => 'Enter item name';

  @override
  String get enterQuantity => 'Enter quantity';

  @override
  String get pleaseEnterItemOrServiceName =>
      'Please enter item or service name';

  @override
  String get egMilkMedicalGroceries =>
      'e.g., Milk, Medical Treatment, Groceries';

  @override
  String get egQuantityExamples => 'e.g., 2 liters, 1 session, 5 kg';

  @override
  String get whatDidYouGiveOrTake => 'What did you give or take?';

  @override
  String get howMany => 'How many?';

  @override
  String get comment_settlement => '========== Settlement ==========';

  @override
  String get settlement => 'Settlement';

  @override
  String get settleUp => 'Settle Up';

  @override
  String get markAsSettled => 'Mark as Settled';

  @override
  String get settleAmount => 'Settle Amount';

  @override
  String get settleBalance => 'Settle Balance';

  @override
  String get settlementTransaction => 'Settlement Transaction';

  @override
  String get balanceSettledSuccessfully => 'Balance settled successfully';

  @override
  String get clearThisBalance => 'Clear this balance';

  @override
  String get fullSettlement => 'Full Settlement';

  @override
  String get partialSettlement => 'Partial Settlement';

  @override
  String get settlementAmount => 'Settlement Amount';

  @override
  String get upiOptions => 'UPI options';

  @override
  String get payOrRequestThroughUpi => 'Pay or request through UPI';

  @override
  String get upiSettlement => 'UPI settlement';

  @override
  String get youNeedToPay => 'You need to pay';

  @override
  String get youNeedToReceive => 'You need to receive';

  @override
  String get payUsingUpiId => 'Pay using UPI ID';

  @override
  String get openUpiAppWithSavedUpiId =>
      'Open your preferred UPI app using the saved UPI ID';

  @override
  String get addContactUpiIdFirst => 'Add the contact’s UPI ID first';

  @override
  String get openPreferredUpiApp => 'Open your preferred UPI app';

  @override
  String get sharePaymentLinkToReceive =>
      'Share a payment link to receive money';

  @override
  String get usePhoneNumberInUpiApp => 'Use phone number in UPI app';

  @override
  String get payUsingPhoneNumber => 'Pay using phone number';

  @override
  String get phoneNumberPaymentDescription =>
      'Copy the number and search for the contact manually in your UPI app';

  @override
  String get phoneNumberCannotBeVerified =>
      'HisaabMate cannot verify this phone number as a UPI payment address.';

  @override
  String get copyNumber => 'Copy number';

  @override
  String get copyNumberAndOpenUpiApp => 'Copy number & open UPI app';

  @override
  String get openUpiApp => 'Open UPI app';

  @override
  String get numberCopied => 'Number copied';

  @override
  String get verifyRecipientBeforePaying =>
      'Verify the recipient before paying';

  @override
  String get searchForNumberOrSelectContact =>
      'Search for this number or select the contact';

  @override
  String get confirmRecipientName => 'Confirm the recipient name';

  @override
  String get confirmPaymentAmount => 'Confirm the payment amount';

  @override
  String get enterUpiPinOnlyInUpiApp =>
      'Enter your UPI PIN only inside your UPI app';

  @override
  String get sendThroughWhatsAppOrAnotherApp =>
      'Send through WhatsApp or another app';

  @override
  String get addYourUpiId => 'Add your UPI ID';

  @override
  String addContactUpiId(Object contactName) {
    return 'Add $contactName\'s UPI ID';
  }

  @override
  String get requiredToPayThroughUpi =>
      'Required to pay this contact through UPI.';

  @override
  String get requiredToRequestMoney => 'Required to request money through UPI.';

  @override
  String get saveAndContinue => 'Save & continue';

  @override
  String get notNow => 'Not now';

  @override
  String get upi => 'UPI';

  @override
  String get payByUpi => 'Pay by UPI';

  @override
  String get requestViaUpi => 'Request via UPI';

  @override
  String get shareRequest => 'Share request';

  @override
  String get sharePaymentDetails => 'Share payment details';

  @override
  String get upiRequestShareSubject => 'HisaabMate UPI Request';

  @override
  String get upiPaymentDetailsShareSubject => 'HisaabMate Payment Details';

  @override
  String upiRequestShareMessage(
    Object contactName,
    Object amount,
    Object ownerName,
    Object appName,
    Object upiUri,
  ) {
    return 'Hi $contactName 👋\n\nCould you please send $amount to $ownerName (me) to settle our balance on $appName?\n\nUPI link:\n$upiUri\n\nThanks,\n$ownerName';
  }

  @override
  String upiPaymentDetailsShareMessage(
    Object contactName,
    Object amount,
    Object appName,
    Object upiUri,
    Object ownerName,
  ) {
    return 'Hi $contactName 👋\n\nHere’s the UPI link for $amount to settle our balance on $appName.\n\nUPI link:\n$upiUri\n\nThanks,\n$ownerName';
  }

  @override
  String get upiIdRequired => 'Your UPI ID is required to request money.';

  @override
  String get contactUpiIdRequired =>
      'This contact\'s UPI ID is required to pay by UPI.';

  @override
  String get noUpiAppFound => 'No UPI app was found on this device.';

  @override
  String get paymentCompleted => 'Did the payment complete?';

  @override
  String get recordUpiSettlement => 'Record UPI settlement';

  @override
  String get paymentReference => 'Payment reference (Optional)';

  @override
  String get upiPaymentCancelled => 'Payment was not recorded.';

  @override
  String get requestSharedSuccessfully => 'Request shared successfully';

  @override
  String get paymentDetailsSharedSuccessfully =>
      'Payment details shared successfully';

  @override
  String get copyUpiLink => 'Copy UPI link';

  @override
  String get enterSettlementAmount => 'Enter settlement amount';

  @override
  String get currentBalance => 'Current Balance';

  @override
  String settleWithContact(Object contactName) {
    return 'Settle with $contactName';
  }

  @override
  String settlementWithContact(Object contactName) {
    return 'Settlement with $contactName';
  }

  @override
  String get directBalance => 'Direct balance';

  @override
  String get splitBalance => 'Group expense balance';

  @override
  String get netSettlement => 'Net settlement';

  @override
  String netSettlementAmount(Object amount) {
    return 'Net settlement: $amount';
  }

  @override
  String get offsettingBalances => 'Balances matched';

  @override
  String get noCashPaymentNeeded => 'No money paid';

  @override
  String get noCashNeededOffset =>
      'No money needs to be paid. Your direct and group expense balances will be cleared, and your history will stay visible.';

  @override
  String get clearOffsettingBalances => 'Clear balances';

  @override
  String contactPaysYou(Object contactName, Object amount) {
    return '$contactName pays you $amount.';
  }

  @override
  String youPayContact(Object contactName, Object amount) {
    return 'You pay $contactName $amount.';
  }

  @override
  String get contactSettlementKeepsHistory =>
      'This will clear the contact balance. Your transaction history will stay visible.';

  @override
  String remainingAfterSettlement(Object amount) {
    return 'Remaining after settlement: $amount';
  }

  @override
  String get directBalanceSettlement => 'Direct balance settlement';

  @override
  String get directAndSplitBalanceOffset => 'Matched against each other';

  @override
  String get internalBalanceAdjustment => 'Cleared by matching balances';

  @override
  String get contactSettlementPayment => 'Contact settlement';

  @override
  String get contactSettlementOffset => 'Balances matched';

  @override
  String get clearedBreakdown => 'Cleared';

  @override
  String matchedAmount(Object amount) {
    return 'Matched: $amount';
  }

  @override
  String get matchedBalanceExplanation =>
      'This amount was cleared by matching what you owed against what they owed.';

  @override
  String get balancesClearedTogetherNote =>
      'Note: Direct and group expense balances were cleared together, so only the net amount was paid.';

  @override
  String get balancesCancelledNoPaymentNote =>
      'Note: Both balances cancelled each other, so no payment was needed.';

  @override
  String get balancesClearedTogetherReportNote =>
      'Note: Direct and group expense balances were cleared together.';

  @override
  String get cashBorrowBalance => 'Cash / borrow balance';

  @override
  String get settleCashBorrowBalance => 'Settle cash/borrow balance';

  @override
  String excludingSplitBalances(Object amount) {
    return '$amount excluding group expense balances';
  }

  @override
  String splitBalanceAmount(Object amount) {
    return 'Group expense balance: $amount';
  }

  @override
  String get settleSplitsFromSplitDetails =>
      'Settle group expenses from Group Expense Details';

  @override
  String get setToFullBalance => 'Set to full balance';

  @override
  String get settlePartial => 'Settle Partial';

  @override
  String get settleFull => 'Settle Full';

  @override
  String get partialSettlementInfoPositive =>
      'A settlement entry will be added for the amount you receive.';

  @override
  String get partialSettlementInfoNegative =>
      'A settlement entry will be added for the amount you pay.';

  @override
  String get fullSettlementInfoPositive =>
      'A settlement entry will be added for the full amount you receive.';

  @override
  String get fullSettlementInfoNegative =>
      'A settlement entry will be added for the full amount you pay.';

  @override
  String get comment_dialogs_delete => '========== Delete Dialogs ==========';

  @override
  String get deleteExpenseTitle => 'Delete Expense?';

  @override
  String get deleteExpenseMessage =>
      'Are you sure you want to delete this expense?';

  @override
  String get deleteTransactionTitle => 'Delete Transaction?';

  @override
  String get deleteTransactionMessage =>
      'Are you sure you want to delete this transaction?';

  @override
  String get deleteSplitTitle => 'Delete Group Expense?';

  @override
  String get deleteSplitMessage =>
      'Are you sure you want to delete this group expense?';

  @override
  String get actionCannotBeUndone => 'This action cannot be undone';

  @override
  String get permanentlyDelete => 'PERMANENTLY DELETE:';

  @override
  String get thisActionCannotBeUndone =>
      'This action cannot be undone. The expense will be permanently removed from your records.';

  @override
  String get comment_dialogs_clear_data =>
      '========== Clear Data Dialog ==========';

  @override
  String get clearAllData => 'Clear All Data';

  @override
  String get clearAllDataTitle => 'Clear All Data?';

  @override
  String get clearAllDataMessage => 'This will permanently delete everything';

  @override
  String get deleteEverything => 'Delete Everything';

  @override
  String get deletingData => 'Deleting data...';

  @override
  String get allDataCleared => 'All data has been cleared';

  @override
  String get currentDataWillBeDeleted =>
      'Current data will be permanently deleted:';

  @override
  String get allDataHasBeenCleared => 'All data has been cleared';

  @override
  String get thisWillPermanentlyDelete => 'This will PERMANENTLY DELETE:';

  @override
  String get allTransactionsItem => 'All transactions';

  @override
  String get allExpensesItem => 'All expenses';

  @override
  String get allSplitExpensesItem => 'All group expenses';

  @override
  String get allContactReferencesItem => 'All contact references';

  @override
  String get considerExportingDataFirst =>
      'Consider exporting your data first. This action cannot be undone!';

  @override
  String get comment_dialogs_export => '========== Export Dialog ==========';

  @override
  String get exportData => 'Export Data';

  @override
  String get exportDataTitle => 'Export Data';

  @override
  String get exportDataMessage =>
      'Create a backup file containing all your data';

  @override
  String get whatWillBeExported => 'What will be exported:';

  @override
  String get allTransactionsLendBorrow => 'All transactions (lend/borrow)';

  @override
  String get allPersonalExpenses => 'All personal expenses';

  @override
  String get allSplitExpenses => 'All group expenses';

  @override
  String get contactReferences => 'Contact references and photos';

  @override
  String get receiptFilesInBackup => 'Receipt attachments';

  @override
  String get canShareBackupFile =>
      'You can share the backup file or save it for later import';

  @override
  String get backupSecurityWarning =>
      'This backup contains sensitive records, receipt files, contacts, UPI IDs, and photos. It will be encrypted with a password you enter. The password is required to restore it and cannot be recovered by HisaabMate.';

  @override
  String get backupPasswordTitle => 'Protect your backup';

  @override
  String get importBackupPasswordTitle => 'Unlock backup';

  @override
  String get backupPasswordLabel => 'Password';

  @override
  String get confirmBackupPasswordLabel => 'Confirm password';

  @override
  String get backupPasswordHint => 'Use a long passphrase';

  @override
  String get backupPasswordRecommendation =>
      'Choose at least 8 characters. A longer passphrase is recommended. HisaabMate does not store this password.';

  @override
  String get backupPasswordRequired => 'Enter a password.';

  @override
  String get backupPasswordTooShort =>
      'Password must be at least 8 characters.';

  @override
  String get backupPasswordsDoNotMatch => 'Passwords do not match.';

  @override
  String get backupPasswordCannotBeRecovered =>
      'Forgotten passwords cannot be recovered. Keep it somewhere safe.';

  @override
  String get backupPasswordRequiredForRestore =>
      'Enter the password used when this backup was created.';

  @override
  String get incorrectBackupPassword => 'Incorrect password or damaged backup.';

  @override
  String get backupTamperedOrInvalid =>
      'The backup is damaged or has been modified.';

  @override
  String get encryptBackup => 'Encrypt backup';

  @override
  String get unlockBackup => 'Unlock';

  @override
  String get encryptedBackupShareWarning =>
      'This encrypted backup contains sensitive information. The recipient still needs the password to restore it.';

  @override
  String get legacyBackupTitle => 'Older backup';

  @override
  String get legacyBackupWarning =>
      'This backup is not password-protected. It can be imported, but anyone who gets the file may read its contents. Export it again to create a new encrypted backup.';

  @override
  String get continueImport => 'Continue import';

  @override
  String get preparingExport => 'Preparing export...';

  @override
  String get exportSuccessful => 'Export Successful!';

  @override
  String get savedInBackupsFolder => 'Saved to the selected location';

  @override
  String get exportFailed => 'Export failed';

  @override
  String get comment_dialogs_import => '========== Import Dialog ==========';

  @override
  String get importData => 'Import Data';

  @override
  String get importDataTitle => 'Import Data';

  @override
  String get importDataMessage => 'Restore data from backup file';

  @override
  String get thisWillReplaceAllData =>
      '⚠️ Warning: This will REPLACE all your current data!';

  @override
  String get makeSureHaveBackup =>
      'Make sure you have a backup before proceeding!';

  @override
  String get importingData => 'Importing data...';

  @override
  String get importSuccessful => 'Import Successful!';

  @override
  String get successfullyImported => 'Successfully imported:';

  @override
  String get restartRecommended => 'Restart recommended for best experience';

  @override
  String get restartRecommendedMessage => 'Restart recommended';

  @override
  String get importFailed => 'Import failed';

  @override
  String get thisWillReplaceAllDataWarning => 'This will REPLACE all data!';

  @override
  String get currentDataWillBePermanentlyDeleted =>
      'Current data will be permanently deleted:';

  @override
  String get allTransactionsDeleted => 'All transactions';

  @override
  String get allExpensesDeleted => 'All expenses';

  @override
  String get allSplitsDeleted => 'All group expenses';

  @override
  String get comment_settings => '========== Settings ==========';

  @override
  String get appearance => 'Appearance';

  @override
  String get dataManagement => 'Data Management';

  @override
  String get security => 'Security';

  @override
  String get appLockDiscoveryTitle => 'Protect your app';

  @override
  String get appLockDiscoveryMessage =>
      'Use fingerprint, Face ID, or device credentials to protect your records. Enable it in Security.';

  @override
  String get appLockDiscoverySetUp => 'Set up now';

  @override
  String get appLockDiscoveryMaybeLater => 'Maybe later';

  @override
  String get appLockDiscoveryDontShowAgain => 'Don\'t show again';

  @override
  String get appLockDiscoveryMenuLabel => 'More App Lock options';

  @override
  String get appLock => 'App Lock';

  @override
  String get appLockEnabledSubtitle =>
      'Uses device authentication and locks after 1 minute.';

  @override
  String get appLockDisabledSubtitle =>
      'Protect the app with fingerprint, Face ID, or device credentials.';

  @override
  String get appLockLockedTitle => 'App locked';

  @override
  String get appLockLockedMessage =>
      'Authenticate to continue using HisaabMate. Your device handles the biometric or credential check.';

  @override
  String get unlockApp => 'Unlock';

  @override
  String get appLockAuthenticating => 'Authenticating...';

  @override
  String get appLockAuthenticationReason => 'Authenticate to unlock HisaabMate';

  @override
  String get appLockAuthenticationCancelled =>
      'Authentication was cancelled. Tap Unlock to try again.';

  @override
  String get appLockAuthenticationUnavailable =>
      'Device authentication is unavailable. Set up a device PIN, password, pattern, or biometric method first.';

  @override
  String get appLockAuthenticationFailed =>
      'Authentication failed. Your data is still locked.';

  @override
  String get appLockAuthenticationLockedOut =>
      'Device authentication is temporarily locked. Use your device credentials or try again later.';

  @override
  String get appLockDeviceCredentialNote =>
      'Fingerprint, Face ID, PIN, pattern, or password is handled by your device. HisaabMate does not store biometric data.';

  @override
  String get appLockSettingsLoadFailed =>
      'Security settings could not be loaded. Retry before continuing.';

  @override
  String get information => 'Information';

  @override
  String get dangerZone => 'Danger Zone';

  @override
  String get comment_theme => '========== Theme ==========';

  @override
  String get theme => 'Theme';

  @override
  String get lightMode => 'Light Mode';

  @override
  String get darkMode => 'Dark Mode';

  @override
  String get systemDefault => 'System Default';

  @override
  String get brightAndClean => 'Bright and clean';

  @override
  String get easyOnEyes => 'Easy on the eyes';

  @override
  String get followDeviceSettings => 'Follow device settings';

  @override
  String get comment_backup => '========== Backup & Restore ==========';

  @override
  String get backup => 'Backup';

  @override
  String get restore => 'Restore';

  @override
  String get createBackup => 'Create backup of all data';

  @override
  String get restoreFromBackup => 'Restore from backup file';

  @override
  String get howItWorks => 'How It Works';

  @override
  String get learnBackupRestore => 'Learn about backup & restore';

  @override
  String get howBackupWorks => 'How Backup Works';

  @override
  String get createsJsonFile =>
      'Creates an encrypted backup archive containing:';

  @override
  String get fileSavedLocally =>
      'Choose where to save the encrypted backup or share it with another app.';

  @override
  String get restoresDataFromBackup => 'Restores data from backup:';

  @override
  String get replacesAllCurrentData => 'Replaces all current data';

  @override
  String get importsAllRecords => 'Imports all records';

  @override
  String get maintainsRelationships => 'Maintains relationships';

  @override
  String get alwaysExportBeforeImporting =>
      '⚠️ Always export before importing!';

  @override
  String get bestPractices => 'Best Practices';

  @override
  String get exportRegularly => 'Export regularly (weekly/monthly)';

  @override
  String get storeInCloudStorage => 'Store backups in cloud storage';

  @override
  String get neverDeleteLastBackup => 'Never delete your last backup';

  @override
  String get shareBackupsSecurely =>
      'Share backups only with apps and people you trust';

  @override
  String get backupFilesInJson =>
      'New backups encrypt your records, receipt attachments, contact details, UPI IDs, and saved contact photos with your password. Receipt files are included in this encrypted export, not automatic device backups. HisaabMate cannot recover a forgotten password.';

  @override
  String get receiptAttachment => 'Receipt attachment';

  @override
  String get receiptOptional => 'Receipt (Optional)';

  @override
  String get receiptOptionalSizeLimit => 'Optional · up to 5 MB';

  @override
  String get undoReceiptRemoval => 'Undo';

  @override
  String get addReceipt => 'Add receipt';

  @override
  String get replaceReceipt => 'Replace receipt';

  @override
  String get removeReceipt => 'Remove receipt';

  @override
  String get takeReceiptPhoto => 'Take receipt photo';

  @override
  String get chooseReceiptImage => 'Choose image';

  @override
  String get chooseReceiptPdf => 'Choose PDF';

  @override
  String get viewReceipt => 'View receipt';

  @override
  String get receiptWillBeRemoved => 'Receipt will be removed when you save';

  @override
  String get receiptUnavailable =>
      'This receipt is not available on this device. Restore it from an encrypted HisaabMate backup or add it again.';

  @override
  String get receiptFileTooLarge => 'Receipt files must be 5 MB or smaller.';

  @override
  String get receiptImageTooLarge =>
      'This image could not be reduced to 5 MB while keeping it readable. Try another photo.';

  @override
  String get receiptInvalidFile =>
      'This receipt file is invalid or unsupported.';

  @override
  String get receiptPreviewFailed =>
      'This receipt could not be opened. It may be damaged or password-protected.';

  @override
  String get receiptAttachmentFailed =>
      'The record was saved, but its receipt could not be attached. You can add it from the record details.';

  @override
  String get receiptExportFailed =>
      'The receipt backup could not be prepared. Check available device storage and try again.';

  @override
  String get receiptBackupIssue =>
      'A receipt file is missing or invalid. Check the attachment and try again.';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get takePhoto => 'Take photo';

  @override
  String get chooseFromGallery => 'Choose from gallery';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get photoUpdated => 'Photo updated';

  @override
  String get failedToUpdatePhoto => 'Failed to update photo';

  @override
  String get photoCouldNotBeSaved =>
      'Photo could not be saved. Contact will be added without photo.';

  @override
  String get comment_about => '========== About ==========';

  @override
  String get version => 'Version';

  @override
  String get termsOfService => 'Terms of Service';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get viewTermsAndConditions => 'View terms and conditions';

  @override
  String get yourDataStaysOnDevice =>
      'Your data stays on your device unless you export or share it';

  @override
  String get openPrivacyPolicy => 'Open full privacy policy';

  @override
  String get termsOfServiceContent =>
      'HisaabMate helps you record personal financial information. It does not provide financial, legal, or tax advice, process payments, or verify receipt files. You are responsible for checking your records and sharing receipts carefully.';

  @override
  String get privacyPolicyContent =>
      'HisaabMate stores your ledger records, expenses, receipt attachments, contact details, UPI IDs, and profile photos locally on your device. Receipt files are excluded from automatic device backups and are included in password-encrypted app exports. We do not send them to our servers. See the full privacy policy for details.';

  @override
  String get developedBy => 'Developed By: Sagar Haridas Kalel';

  @override
  String get comment_permissions => '========== Permissions ==========';

  @override
  String get storagePermissionDenied => 'Storage permission denied';

  @override
  String get contactsPermissionDenied => 'Contacts permission denied';

  @override
  String get permissionRequired => 'Permission Required';

  @override
  String get grantPermission => 'Grant Permission';

  @override
  String get comment_empty_states => '========== Empty States ==========';

  @override
  String get noTransactionsYet => 'No transactions yet';

  @override
  String get startTrackingBorrowLend =>
      'Start tracking your lending and borrowing to stay organized';

  @override
  String get startTrackingYourMoney =>
      'Start tracking your money by adding your first transaction';

  @override
  String get noContactTransactions => 'No transactions found';

  @override
  String get noMatchingTransactions => 'No matching transactions';

  @override
  String get noCashTransactions => 'No cash transactions';

  @override
  String get noUdhariTransactions => 'No udhari transactions';

  @override
  String get noMatchingCashTransactions => 'No matching cash transactions';

  @override
  String get noMatchingUdhariTransactions => 'No matching udhari transactions';

  @override
  String get addFirstTransaction => 'Add your first transaction to get started';

  @override
  String get addYourFirstCashTransaction => 'Add your first cash transaction';

  @override
  String get addYourFirstUdhariTransaction =>
      'Add your first udhari transaction';

  @override
  String get addFirstExpense => 'Add your first expense to get started';

  @override
  String get addFirstSplit => 'Add your first group expense to get started';

  @override
  String get tryAdjustingFilters => 'Try adjusting your filters';

  @override
  String get tryDifferentSearchTerm => 'Try a different search term';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get comment_view_modes => '========== View Modes ==========';

  @override
  String get viewMode => 'View Mode';

  @override
  String get contactsView => 'Contacts';

  @override
  String get cashView => 'Cash';

  @override
  String get udhariView => 'Udhari';

  @override
  String get allView => 'All';

  @override
  String get comment_validation => '========== Validation Messages ==========';

  @override
  String get fieldRequired => 'This field is required';

  @override
  String get invalidEmail => 'Invalid email address';

  @override
  String get invalidPhone => 'Invalid phone number';

  @override
  String get invalidAmount => 'Invalid amount';

  @override
  String get amountTooLow => 'Amount is too low';

  @override
  String get amountTooHigh => 'Amount is too high';

  @override
  String get pleaseSelectDate => 'Please select a date';

  @override
  String get pleaseSelectCategory => 'Please select a category';

  @override
  String get pleaseAddAtLeastOneParticipant =>
      'Please add at least one participant';

  @override
  String get amountPaidCannotExceedTotal =>
      'Amount you paid cannot exceed total amount';

  @override
  String get totalSharesExceedTotal => 'Total shares exceed the total amount';

  @override
  String get comment_actions => '========== Actions ==========';

  @override
  String get viewDetails => 'View Details';

  @override
  String get editDetails => 'Edit Details';

  @override
  String get deleteRecord => 'Delete Record';

  @override
  String get shareData => 'Share Data';

  @override
  String get downloadBackup => 'Download Backup';

  @override
  String get uploadBackup => 'Upload Backup';

  @override
  String get comment_tips => '========== Tips & Hints ==========';

  @override
  String get tip => 'Tip';

  @override
  String get hint => 'Hint';

  @override
  String get note => 'Note';

  @override
  String get info => 'Info';

  @override
  String get warning => 'Warning';

  @override
  String get selectContactFirst => 'Please select a contact first';

  @override
  String get fillAllRequiredFields => 'Please fill all required fields';

  @override
  String get dataWillBeLost => 'Your data will be lost';

  @override
  String get cannotBeUndone => 'This cannot be undone';

  @override
  String get comment_currencies => '========== Currency ==========';

  @override
  String get currency => 'Currency';

  @override
  String get rupee => '₹';

  @override
  String get rupees => 'Rupees';

  @override
  String get inr => 'INR';

  @override
  String get zeroDecimal => '0.00';

  @override
  String get comment_time_periods => '========== Time Periods ==========';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get thisWeek => 'This Week';

  @override
  String get lastWeek => 'Last Week';

  @override
  String get thisMonth => 'This Month';

  @override
  String get lastMonth => 'Last Month';

  @override
  String get thisYear => 'This Year';

  @override
  String get allTime => 'All Time';

  @override
  String get custom => 'Custom';

  @override
  String get comment_actions_menu => '========== Transaction Menu ==========';

  @override
  String get selectTransactionType => 'Select Transaction Type';

  @override
  String get whatWouldYouLikeToDo => 'What would you like to do?';

  @override
  String get chooseTransactionType => 'Choose transaction type';

  @override
  String get comment_error_messages => '========== Error Messages ==========';

  @override
  String get error => 'Error';

  @override
  String get somethingWentWrong => 'Something went wrong';

  @override
  String get tryAgain => 'Try again';

  @override
  String get failedToLoad => 'Failed to load';

  @override
  String get failedToSave => 'Failed to save';

  @override
  String get failedToDelete => 'Failed to delete';

  @override
  String get failedToUpdate => 'Failed to update';

  @override
  String get noInternetConnection => 'No internet connection';

  @override
  String get timeoutError => 'Request timed out';

  @override
  String get shareFailed => 'Failed to share';

  @override
  String get comment_success_messages =>
      '========== Success Messages ==========';

  @override
  String get success => 'Success';

  @override
  String get savedSuccessfully => 'Saved successfully';

  @override
  String get deletedSuccessfully => 'Deleted successfully';

  @override
  String get updatedSuccessfully => 'Updated successfully';

  @override
  String get exportedSuccessfully => 'Exported successfully';

  @override
  String get importedSuccessfully => 'Imported successfully';

  @override
  String get comment_badges => '========== Badges ==========';

  @override
  String get youGaveBadge => 'YOU GAVE';

  @override
  String get youGotBadge => 'YOU GOT';

  @override
  String get cashBadge => 'CASH';

  @override
  String get udhariBadge => 'UDHARI';

  @override
  String get settledBadge => 'SETTLED';

  @override
  String get pendingBadge => 'PENDING';

  @override
  String get paidBadge => 'PAID';

  @override
  String get noActionBadge => 'NO ACTION';

  @override
  String get comment_misc => '========== Miscellaneous ==========';

  @override
  String get loading => 'Loading...';

  @override
  String get pleaseWait => 'Please wait';

  @override
  String get processing => 'Processing...';

  @override
  String get searching => 'Searching...';

  @override
  String get noResults => 'No results found';

  @override
  String get tryDifferentSearch => 'Try a different search';

  @override
  String get refresh => 'Refresh';

  @override
  String get reload => 'Reload';

  @override
  String get more => 'More';

  @override
  String get less => 'Less';

  @override
  String get showMore => 'Show More';

  @override
  String get showLess => 'Show Less';

  @override
  String get allCaughtUp => 'All caught up';

  @override
  String get noMoreData => 'No more data';

  @override
  String get noMoreRecords => 'No more records';

  @override
  String get viewAll => 'View All';

  @override
  String get seeAll => 'See All';

  @override
  String get collapse => 'Collapse';

  @override
  String get expand => 'Expand';

  @override
  String get details => 'Details';

  @override
  String get summary => 'Summary';

  @override
  String get total => 'Total';

  @override
  String get subtotal => 'Subtotal';

  @override
  String get ofText => 'of';

  @override
  String get toText => 'to';

  @override
  String get fromText => 'from';

  @override
  String get withText => 'with';

  @override
  String get byText => 'by';

  @override
  String get onText => 'on';

  @override
  String get atText => 'at';

  @override
  String get inText => 'in';

  @override
  String get trans => 'Trans';

  @override
  String get exp => 'Expenses';

  @override
  String get all => 'All';

  @override
  String get personSmall => 'person';

  @override
  String get peopleSmall => 'people';

  @override
  String get yourProfile => 'Your Profile';

  @override
  String get setYourName => 'Set your name';

  @override
  String get nameUsedInSharedSplits => 'Used in group expenses and reports';

  @override
  String get nameUsedInSharedMessages =>
      'Used in messages shared outside HisaabMate';

  @override
  String get helpFriendsRecognizeYou =>
      'Help friends recognize who paid or owes';

  @override
  String get yourNameRequired => 'Your Name *';

  @override
  String get yourUpiIdOptional => 'Your UPI ID (Optional)';

  @override
  String get pleaseEnterYourName => 'Please enter your name';

  @override
  String get profileSaved => 'Profile saved';

  @override
  String get moreOptions => 'More options';

  @override
  String get sharePdfStatement => 'Share PDF Statement';

  @override
  String get shareLedgerPdf => 'Share Ledger PDF';

  @override
  String get preparingStatement => 'Preparing statement...';

  @override
  String get preparingInvoice => 'Preparing invoice...';

  @override
  String get last15Days => 'Last 15 days';

  @override
  String get last3Months => 'Last 3 months';

  @override
  String get last6Months => 'Last 6 months';

  @override
  String get last1Year => 'Last 1 year';

  @override
  String get customRange => 'Custom range';

  @override
  String get borrowLedgerStatement => 'HisaabMate Statement';

  @override
  String get borrowLedgerFullStatement => 'HisaabMate Full Statement';

  @override
  String contactStatementShareSubject(Object contactName) {
    return 'HisaabMate Statement - $contactName';
  }

  @override
  String get ledgerStatementShareSubject => 'HisaabMate Ledger Statement';

  @override
  String contactStatementShareMessage(
    Object contactName,
    Object appName,
    Object dateRange,
    Object ownerName,
  ) {
    return 'Hi $contactName 👋\n\nHere’s your $appName statement for $dateRange.\n\nThe statement is attached for your reference.\n\nThanks,\n$ownerName';
  }

  @override
  String ledgerStatementShareMessage(
    Object appName,
    Object dateRange,
    Object ownerName,
  ) {
    return 'Hi everyone 👋\n\nHere’s the $appName ledger statement for $dateRange.\n\nThe statement is attached for your reference.\n\nThanks,\n$ownerName';
  }

  @override
  String get splitInvoice => 'Group Expense Invoice';

  @override
  String splitInvoiceFrom(Object ownerName, Object splitTitle) {
    return 'Group expense invoice from $ownerName: $splitTitle';
  }

  @override
  String splitInvoiceSubject(Object splitTitle) {
    return 'HisaabMate Group Expense Invoice - $splitTitle';
  }

  @override
  String splitInvoiceShareMessage(
    Object appName,
    Object splitTitle,
    Object ownerName,
  ) {
    return 'Hi everyone 👋\n\nHere’s the $appName group expense invoice for “$splitTitle”.\n\nPlease review the amounts and group expense details in the attachment.\n\nThanks,\n$ownerName';
  }

  @override
  String get period => 'Period';

  @override
  String get generatedBy => 'Generated by';

  @override
  String get generatedOn => 'Generated on';

  @override
  String ownerPaid(Object ownerName) {
    return '$ownerName paid';
  }

  @override
  String ownerShare(Object ownerName) {
    return '$ownerName\'s share';
  }

  @override
  String ownerBalance(Object ownerName) {
    return '$ownerName\'s balance';
  }

  @override
  String ownerGets(Object ownerName) {
    return '$ownerName gets';
  }

  @override
  String ownerGives(Object ownerName) {
    return '$ownerName gives';
  }

  @override
  String ownerToReceive(Object ownerName) {
    return '$ownerName to receive';
  }

  @override
  String ownerToPay(Object ownerName) {
    return '$ownerName to pay';
  }

  @override
  String ownerGave(Object ownerName) {
    return '$ownerName gave';
  }

  @override
  String ownerGot(Object ownerName) {
    return '$ownerName got';
  }

  @override
  String get routedThroughTrustedPerson => 'Routed through trusted person';

  @override
  String get optimizedRouteLabel => 'Optimized route';

  @override
  String get opening => 'Opening';

  @override
  String get closing => 'Closing';

  @override
  String get noTransactionsInDateRange =>
      'No transactions found for this date range.';

  @override
  String get allCategories => 'All categories';

  @override
  String get gaveOnly => 'Gave only';

  @override
  String get gotOnly => 'Got only';

  @override
  String get searchLabel => 'Search';

  @override
  String get sortTransactions => 'Sort transactions';

  @override
  String get transactionDateNewest => 'Transaction date: Newest first';

  @override
  String get transactionDateOldest => 'Transaction date: Oldest first';

  @override
  String get addedDateNewest => 'Added date: Newest first';

  @override
  String get addedDateOldest => 'Added date: Oldest first';

  @override
  String yourCalculatedShare(Object amount) {
    return 'Your share: $amount';
  }

  @override
  String yourCalculatedShareHelp(Object total, Object assigned) {
    return '$total total - $assigned assigned to others';
  }

  @override
  String get comment_language => '========== Language ==========';

  @override
  String get languageChangedTo => 'Language changed to';

  @override
  String get english => 'English';

  @override
  String get hindi => 'हिंदी';

  @override
  String get marathi => 'मराठी';

  @override
  String get groupParticipation => 'Group participation';

  @override
  String get groupPayment => 'Group payment';

  @override
  String get noPaymentNeeded => 'No payment needed';

  @override
  String get paymentMethodReport => 'Method';

  @override
  String get manualPaymentReport => 'Manual';

  @override
  String get paymentReferenceReport => 'Reference';

  @override
  String get groupHistoryBalanceNote =>
      'Group participation and payment rows show history. Current group balances already include them, so they are not added to these totals.';
}
