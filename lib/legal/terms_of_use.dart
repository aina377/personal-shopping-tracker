import 'package:flutter/material.dart';

import '../widgets/ui/ui.dart';

/// One numbered part of the Terms of Use.
class TermsSection {
  const TermsSection(this.title, this.body);

  final String title;
  final String body;
}

/// The Terms of Use, kept as data so the page and the tests read the same
/// text.
const String termsLastUpdated = '30 December 2026';

const List<TermsSection> termsOfUseSections = <TermsSection>[
  TermsSection(
    'About this app',
    'Personal Shopping Tracker is a final year project made at UiTM Jasin. '
        'It helps you record shopping expenses, set a budget and see how much '
        'you spend, and on what.',
  ),
  TermsSection(
    'Your account',
    'You need a valid email address to register and you must confirm it '
        'before you start. Keep your password to yourself. What happens under '
        'your account is your responsibility, so sign out on a phone that '
        'is not yours.',
  ),
  TermsSection(
    'Record every purchase',
    'This app is for tracking your spending, and tracking only works when '
        'your records are complete. Every total, budget alert and report is '
        'worked out from the expenses you add or scan, so record every '
        'purchase. Expenses that are not recorded are not counted, so your '
        'budget status, alerts and reports will not match what you really '
        'spent. Keeping your records complete is your responsibility.',
  ),
  TermsSection(
    'Tips for a good photo',
    'A clear photo gives the best result. Before you take it:\n'
        '• Make sure there is enough light.\n'
        '• Hold the phone upright (portrait), not sideways.\n'
        '• Keep the camera steady and in focus. A blurry photo cannot be '
        'read.\n'
        '• Keep the receipt straight. Do not take it tilted or upside '
        'down.\n'
        '• Lay the receipt flat and keep the whole receipt inside the '
        'frame.\n'
        '• You are encouraged to zoom in 2x when you take the photo. It '
        'helps the app read small print more accurately.',
  ),
  TermsSection(
    'What the photo must show',
    'The app can only read what appears in the photo. Make sure the receipt '
        'or document shows the details the app reads: item name, quantity, '
        'price of each item, date, time, total, and any voucher, discount, '
        'shipping fee or tax. If a detail is missing from the photo or from '
        'the document itself, the app cannot fill it in. For a long receipt '
        'or an order screen, scan it in several photos so every part is '
        'covered.',
  ),
  TermsSection(
    'Review before you save',
    'The app reads the text on your phone and fills in the form for you, '
        'but it is not always right. Anything the app could not read, or '
        'read wrongly, you must review and complete yourself. Check every '
        'item, quantity, price, date and time before you save the expense. '
        'An expense is only as correct as what you save.',
  ),
  TermsSection(
    'Categories',
    'The app suggests a category by matching keywords in the item name, and '
        'by what you chose for similar names before. Some item names are '
        'short, unusual, spelled differently or written in another language, '
        'so the suggestion may be wrong or missing. Check the category and '
        'change it if needed. If the category is wrong, the reports by '
        'category will be wrong too.',
  ),
  TermsSection(
    'Total Paid on the receipt',
    'After scanning, the app adds up your items, vouchers, discounts and '
        'shipping and compares the result with the Total Paid printed on the '
        'receipt. If they do not match, the app shows the difference. This '
        'can happen because an item was not read or was read wrongly, a '
        'quantity or price was misread, or a voucher, discount, shipping '
        'fee, tax or rounding was missed. You can still save, but you '
        'should check first: compare the items with the receipt, correct '
        'them, add any missing item, or scan the receipt again with a '
        'clearer photo.',
  ),
  TermsSection(
    'What the app keeps',
    'The app keeps your username, email address, expenses, fixed expenses, '
        'budgets, shopping list and budget alerts. It also keeps the receipt '
        'photos and profile photo you choose to add. Everything is linked to '
        'your account and stored in Firebase, a Google service. The app only '
        'shows your records to you.',
  ),
  TermsSection(
    'Budgets and alerts',
    'Totals, reports and budget alerts are worked out from the expenses you '
        'recorded. They help you track your own spending and are not '
        'financial advice. Alerts are also listed under Notifications, so '
        'you can read one you missed on your phone.',
  ),
  TermsSection(
    'Disclaimer',
    'The app, and the people who made it, are not responsible for a '
        'decision or a loss that follows from figures that are incomplete or '
        'wrong because purchases were not recorded, or were not scanned or '
        'reviewed properly. The app is given as it is and may contain '
        'mistakes, change, or be unavailable from time to time.',
  ),
  TermsSection(
    'How you may use it',
    'Use the app for your own shopping records only. Do not try to open '
        'another person\'s records, break the app, or put in content that is '
        'unlawful or that belongs to someone else.',
  ),
  TermsSection(
    'Deleting your data',
    'You can delete your account from the Profile page. This removes your '
        'account and the records linked to it, including your expenses, '
        'budgets, shopping list and alerts. It cannot be undone.',
  ),
  TermsSection(
    'Changes to these terms',
    'These terms may be updated as the project develops. The date at the top '
        'shows when they last changed. Using the app after a change means you '
        'accept the new terms.',
  ),
];

/// Opens the Terms of Use page.
void showTermsOfUse(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const TermsOfUsePage()));
}

/// The Terms of Use, reachable before sign-in (login and Create account) and
/// from Profile once signed in.
class TermsOfUsePage extends StatelessWidget {
  const TermsOfUsePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AuroraScrollPage(
      title: 'Terms of Use',
      overline: 'Please read',
      animate: false,
      slivers: [
        SliverList.list(
          children: [
            Text(
              'Last updated $termsLastUpdated',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < termsOfUseSections.length; i++) ...[
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${termsOfUseSections[i].title}',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _TermsBody(termsOfUseSections[i].body),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ],
    );
  }
}

/// A section's text. A line that starts with a bullet is drawn as a list
/// item, so a list of tips reads as a list.
class _TermsBody extends StatelessWidget {
  const _TermsBody(this.body);

  final String body;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: AppColors.inkSoft,
      fontSize: 13.5,
      height: 1.5,
      fontWeight: FontWeight.w500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in body.split('\n'))
          if (line.startsWith('• '))
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: style),
                  Expanded(child: Text(line.substring(2), style: style)),
                ],
              ),
            )
          else
            Text(line, style: style),
      ],
    );
  }
}

/// "Terms of Use" as a tappable link inside a sentence.
class TermsLink extends StatelessWidget {
  const TermsLink({this.color, super.key});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final linkColor = color ?? AppColors.primaryDeep;
    return InkWell(
      onTap: () => showTermsOfUse(context),
      borderRadius: BorderRadius.circular(4),
      child: Text(
        'Terms of Use',
        style: TextStyle(
          color: linkColor,
          fontWeight: FontWeight.w800,
          decoration: TextDecoration.underline,
          decorationColor: linkColor,
        ),
      ),
    );
  }
}

/// The notice under the login form: signing in, with email or Google, means
/// the student accepts the terms.
class TermsNotice extends StatelessWidget {
  const TermsNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white.withValues(alpha: 0.75),
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('By signing in you agree to the ', style: style),
        const TermsLink(color: AppColors.spark),
      ],
    );
  }
}

/// The tick box on Create account. The student cannot register without it.
class TermsCheckbox extends StatelessWidget {
  const TermsCheckbox({
    required this.value,
    required this.onChanged,
    this.showError = false,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              value: value,
              onChanged: (checked) => onChanged(checked ?? false),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () => onChanged(!value),
                    child: Text(
                      'I have read and agree to the ',
                      style: TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const TermsLink(),
                ],
              ),
            ),
          ],
        ),
        if (showError && !value)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Text(
              'Please agree to the Terms of Use to create your account.',
              style: TextStyle(
                color: AppColors.dangerText,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// A short reminder, shown on the Dashboard and on Reports, that the figures
/// only cover what the student records. Tapping it opens the Terms of Use.
class RecordingReminder extends StatelessWidget {
  const RecordingReminder({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Read the Terms of Use',
      child: GestureDetector(
        onTap: () => showTermsOfUse(context),
        behavior: HitTestBehavior.opaque,
        child: const InfoBanner(
          icon: Icons.fact_check_outlined,
          message:
              'Tracking only works when your records are complete. Record '
              'every purchase, because anything you do not add or scan is not '
              'counted in your budget or reports. Tap to read the Terms of '
              'Use.',
        ),
      ),
    );
  }
}
