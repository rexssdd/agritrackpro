import 'package:flutter/material.dart';
import '../../models/payment_models.dart';
import '../../services/payment_files.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/payment_image.dart';
import '../../widgets/feedback.dart';

class GcashSettingsView extends StatefulWidget {
  const GcashSettingsView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<GcashSettingsView> createState() => _GcashSettingsViewState();
}

class _GcashSettingsViewState extends State<GcashSettingsView> {
  final form = GlobalKey<FormState>();
  final account = TextEditingController(),
      mobile = TextEditingController(),
      business = TextEditingController(),
      owner = TextEditingController();
  late final settings = widget.repo.watchGcashSettings();
  bool hydrated = false, saving = false, enabled = false;
  String image = '';
  @override
  void dispose() {
    for (final controller in [account, mobile, business, owner]) {
      controller.dispose();
    }
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> choose() async {
    try {
      final selected = await PaymentFiles.pickImage(qr: true);
      if (mounted && selected != null) setState(() => image = selected);
    } catch (error) {
      if (mounted) message(paymentErrorText(error));
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (enabled && image.isEmpty) {
      message('Upload your GCash QR before enabling payments.');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.repo.saveGcashQr(image,
          accountName: account.text.trim(),
          mobileNumber: mobile.text.trim(),
          businessName: business.text.trim(),
          ownerName: owner.text.trim(),
          enabled: enabled);
      if (mounted) message('GCash payment settings saved.');
    } catch (error) {
      if (mounted) message(paymentErrorText(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget field(TextEditingController controller, String label,
          {bool phone = false}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextFormField(
              controller: controller,
              enabled: !saving,
              maxLength: phone ? 20 : 120,
              keyboardType: phone ? TextInputType.phone : TextInputType.text,
              decoration: InputDecoration(labelText: label, counterText: ''),
              validator: (value) {
                if (enabled && (value ?? '').trim().isEmpty) {
                  return 'Required when GCash is enabled';
                }
                if (phone &&
                    (value ?? '').isNotEmpty &&
                    !RegExp(r'^(09\d{9}|\+?639\d{9})$')
                        .hasMatch(value!.replaceAll(RegExp(r'[\s()-]'), ''))) {
                  return 'Enter a Philippine mobile number';
                }
                return null;
              }));
  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: settings,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
              child: Text(
                  'Unable to load GCash settings. Check your connection.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!hydrated) {
          final current = GcashSettings(snapshot.data!.data() ?? {});
          account.text = current.accountName;
          mobile.text = current.mobileNumber;
          business.text = current.businessName;
          owner.text = current.ownerName;
          image = current.imageBase64;
          enabled = current.enabled;
          hydrated = true;
        }
        return Form(
            key: form,
            child: ListView(padding: const EdgeInsets.all(20), children: [
              const AgriPageHeader(
                  title: 'GCash payment QR',
                  subtitle:
                      'Upload your existing QR. Verify each payment independently in your GCash app.',
                  icon: Icons.qr_code_2),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Enable GCash payments'),
                                subtitle: Text(enabled
                                    ? 'Available after you save these settings'
                                    : 'Unavailable for new orders'),
                                value: enabled,
                                onChanged: saving
                                    ? null
                                    : (value) {
                                        if (value && image.isEmpty) {
                                          message(
                                              'Upload your GCash QR before enabling payments.');
                                          return;
                                        }
                                        setState(() => enabled = value);
                                      }),
                            const SizedBox(height: 16),
                            field(business, 'Business or farm name'),
                            field(owner, "Owner's name"),
                            field(account, 'GCash account name'),
                            field(mobile, 'GCash mobile number', phone: true),
                            if (image.isNotEmpty)
                              PaymentImage(image)
                            else
                              const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Icon(Icons.qr_code_2, size: 100)),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                                onPressed: saving ? null : choose,
                                icon: const Icon(Icons.photo_library_outlined),
                                label: Text(image.isEmpty
                                    ? 'Upload QR Code'
                                    : 'Replace QR Code')),
                            if (image.isNotEmpty)
                              TextButton.icon(
                                  onPressed: saving
                                      ? null
                                      : () => setState(() {
                                            image = '';
                                            enabled = false;
                                          }),
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('Remove QR Code')),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                                onPressed: saving ? null : save,
                                icon: const Icon(Icons.save_outlined),
                                label: Text(saving
                                    ? 'Saving…'
                                    : 'Save payment settings')),
                            const SizedBox(height: 12),
                            const Text(
                                'Changing this QR affects new orders. Existing orders keep the payment instructions shown at checkout. Never enter a password, OTP, or MPIN here.'),
                          ]))),
            ]));
      });
}
