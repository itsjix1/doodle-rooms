import 'package:material_ui/material_ui.dart';

/// An email address shown on its own line, always left to right so it
/// reads correctly inside Arabic text.
class EmailLine extends StatelessWidget {
  const EmailLine({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        email,
        textDirection: TextDirection.ltr,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }
}
