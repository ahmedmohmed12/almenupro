import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../models/spin_wheel.dart';
import '../../providers/customer_session_provider.dart';
import '../../providers/spin_wheel_provider.dart';
import '../../theme/app_theme.dart';

typedef SpinWheelCompleted = void Function(SpinWheelClaim? claim);

class SpinWheelOverlay extends StatefulWidget {
  const SpinWheelOverlay({
    super.key,
    required this.config,
    required this.restaurantId,
    this.onCompleted,
  });

  final SpinWheelPublicConfig config;
  final String restaurantId;
  final SpinWheelCompleted? onCompleted;

  @override
  State<SpinWheelOverlay> createState() => _SpinWheelOverlayState();
}

enum _SpinStep { wheel, result, phone }

class _SpinWheelOverlayState extends State<SpinWheelOverlay>
    with SingleTickerProviderStateMixin {
  _SpinStep _step = _SpinStep.wheel;
  SpinWheelClaim? _result;
  final _phoneController = TextEditingController();
  final _phoneKey = GlobalKey<FormState>();
  late final AnimationController _spinCtrl;
  Animation<double>? _spinAnim;
  var _localSpinning = false;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _onSpin() async {
    if (_localSpinning) return;
    setState(() => _localSpinning = true);
    final spin = context.read<SpinWheelProvider>();
    final claim = await spin.executeSpin();
    if (!mounted || claim == null) {
      setState(() => _localSpinning = false);
      return;
    }
    final endRadians = claim.rotationDegrees * math.pi / 180;
    _spinAnim = Tween<double>(begin: 0, end: endRadians).animate(
      CurvedAnimation(parent: _spinCtrl, curve: Curves.easeOutCubic),
    );
    _spinCtrl.reset();
    await _spinCtrl.forward();
    if (!mounted) return;
    setState(() {
      _result = claim;
      _step = _SpinStep.result;
      _localSpinning = false;
    });
  }

  void _acceptPrize() {
    final reward = _result?.rewardType ?? 'no_reward';
    if (reward == 'no_reward') {
      _finishWithoutPhone();
      return;
    }
    setState(() => _step = _SpinStep.phone);
  }

  Future<void> _finishWithoutPhone() async {
    final spin = context.read<SpinWheelProvider>();
    spin.markSkipped();
    widget.onCompleted?.call(_result);
  }

  Future<void> _submitPhone() async {
    if (!(_phoneKey.currentState?.validate() ?? false)) return;
    final spin = context.read<SpinWheelProvider>();
    final phone = _phoneController.text.trim();
    final ok = await spin.bindPhoneToClaim(phone);
    if (!ok || !mounted) return;
    await context.read<CustomerSessionProvider>().identify(
      phone,
      restaurantId: widget.restaurantId,
    );
    widget.onCompleted?.call(spin.activeClaim);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final spin = context.watch<SpinWheelProvider>();
    final segments = widget.config.segments;
    final allowSkip = widget.config.allowSkip;

    return Material(
      color: Colors.black.withValues(alpha: 0.62),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        strings.tr('عجلة الحظ', 'Spin wheel'),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.brandMaroon,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_step == _SpinStep.wheel) ...[
                        Text(
                          strings.tr(
                            'لف العجلة واحصل على جائزة قبل تصفح المنيو',
                            'Spin the wheel for a prize before browsing the menu',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF5C4A42)),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: 280,
                          height: 280,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (_spinAnim != null)
                                AnimatedBuilder(
                                  animation: _spinAnim!,
                                  builder: (context, child) {
                                    return Transform.rotate(
                                      angle: _spinAnim!.value,
                                      child: child,
                                    );
                                  },
                                  child: CustomPaint(
                                    size: const Size(280, 280),
                                    painter: _WheelPainter(segments: segments),
                                  ),
                                )
                              else
                                CustomPaint(
                                  size: const Size(280, 280),
                                  painter: _WheelPainter(segments: segments),
                                ),
                              const Icon(
                                Icons.arrow_drop_up,
                                size: 42,
                                color: AppTheme.brandMaroon,
                              ),
                            ],
                          ),
                        ),
                        if (spin.error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            spin.error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _localSpinning || spin.spinning
                                ? null
                                : _onSpin,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.brandMaroon,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: Text(
                              _localSpinning || spin.spinning
                                  ? strings.tr('جاري اللف...', 'Spinning...')
                                  : strings.tr('لف العجلة', 'Spin'),
                            ),
                          ),
                        ),
                        if (allowSkip) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _localSpinning
                                ? null
                                : () {
                                    spin.markSkipped();
                                    widget.onCompleted?.call(null);
                                  },
                            child: Text(strings.tr('تخطي', 'Skip')),
                          ),
                        ],
                      ],
                      if (_step == _SpinStep.result && _result != null) ...[
                        const Icon(
                          Icons.celebration,
                          color: AppTheme.brandOrange,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          strings.tr('مبروك!', 'Congratulations!'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _result!.customerLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.brandMaroon,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _acceptPrize,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.brandMaroon,
                            ),
                            child: Text(strings.tr('استلام الجائزة', 'Claim prize')),
                          ),
                        ),
                      ],
                      if (_step == _SpinStep.phone) ...[
                        Text(
                          strings.tr(
                            'أدخل رقم هاتفك لربط الجائزة ومتابعة الطلب',
                            'Enter your phone to link the prize and continue',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Form(
                          key: _phoneKey,
                          child: TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[\d+\s\-]')),
                            ],
                            decoration: InputDecoration(
                              labelText: strings.tr('رقم الهاتف', 'Phone'),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (v) {
                              final digits =
                                  (v ?? '').replaceAll(RegExp(r'\D'), '');
                              if (digits.length < 8) {
                                return strings.tr(
                                  'رقم غير صالح',
                                  'Invalid phone',
                                );
                              }
                              return null;
                            },
                          ),
                        ),
                        if (spin.error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            spin.error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: spin.loadingConfig ? null : _submitPhone,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.brandMaroon,
                            ),
                            child: Text(strings.tr('متابعة للمنيو', 'Continue to menu')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({required this.segments});

  final List<SpinWheelSegment> segments;

  @override
  void paint(Canvas canvas, Size size) {
    final count = segments.length;
    if (count == 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final sweep = 2 * math.pi / count;
    var start = -math.pi / 2;

    for (var i = 0; i < count; i++) {
      final seg = segments[i];
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.fill;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        paint,
      );

      final labelAngle = start + sweep / 2;
      final tp = TextPainter(
        text: TextSpan(
          text: seg.title,
          style: TextStyle(
            color: seg.textColor,
            fontSize: count > 8 ? 10 : 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: radius * 0.9);

      final lx = center.dx + (radius * 0.55) * math.cos(labelAngle);
      final ly = center.dy + (radius * 0.55) * math.sin(labelAngle);
      canvas.save();
      canvas.translate(lx, ly);
      canvas.rotate(labelAngle + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();

      start += sweep;
    }

    canvas.drawCircle(
      center,
      radius * 0.12,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      center,
      radius * 0.12,
      Paint()
        ..color = AppTheme.brandMaroon
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.segments != segments;
}