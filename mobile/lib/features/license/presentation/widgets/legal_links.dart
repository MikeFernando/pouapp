import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const pouPrivacyUrl = 'https://mikefernando.github.io/pouapp/privacidade.html';
const pouTermsUrl = 'https://mikefernando.github.io/pouapp/termos.html';

/// Privacy and terms links required on the subscription screen.
class LegalLinks extends StatelessWidget {
  const LegalLinks({
    super.key,
    this.color = const Color(0xFF3E4A42),
    this.fontSize,
    this.fontWeight,
    this.showDivider = false,
    this.minTapHeight,
  });

  final Color color;
  final double? fontSize;
  final FontWeight? fontWeight;
  final bool showDivider;
  final double? minTapHeight;

  @override
  Widget build(BuildContext context) {
    final style = fontSize == null && fontWeight == null
        ? null
        : TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: color);
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: color,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: minTapHeight == null ? null : Size(44, minTapHeight!),
      tapTargetSize: minTapHeight == null
          ? null
          : MaterialTapTargetSize.shrinkWrap,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Semantics(
          link: true,
          label: 'Privacidade',
          child: TextButton(
            key: const Key('legal_privacy'),
            onPressed: () => _open(pouPrivacyUrl),
            style: buttonStyle,
            child: Text('Privacidade', style: style),
          ),
        ),
        if (showDivider)
          Container(width: 1, height: 14, color: const Color(0xFFD5D0C4)),
        Semantics(
          link: true,
          label: 'Termos de uso',
          child: TextButton(
            key: const Key('legal_terms'),
            onPressed: () => _open(pouTermsUrl),
            style: buttonStyle,
            child: Text('Termos de uso', style: style),
          ),
        ),
      ],
    );
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
