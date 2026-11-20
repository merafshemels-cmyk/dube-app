import 'package:flutter/material.dart';

import '../theme/dube_theme.dart';

Color _skeletonBase(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? Colors.grey.shade800
      : Colors.grey.shade300;
}

Color _skeletonHighlight(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? Colors.grey.shade700
      : Colors.grey.shade200;
}

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius = 8,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = _skeletonBase(context);
    final highlight = _skeletonHighlight(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(base, highlight, _controller.value),
            borderRadius: BorderRadius.circular(widget.borderRadius),
          ),
        );
      },
    );
  }
}

class SkeletonCircle extends StatelessWidget {
  const SkeletonCircle({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: size,
      height: size,
      borderRadius: size / 2,
    );
  }
}

class SkeletonText extends StatelessWidget {
  const SkeletonText({
    super.key,
    this.width,
    this.height = 14,
    this.lines = 1,
  });

  final double? width;
  final double height;
  final int lines;

  @override
  Widget build(BuildContext context) {
    if (lines <= 1) {
      return SkeletonBox(width: width, height: height, borderRadius: 4);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < lines; i++) ...[
          SkeletonBox(
            width: i == lines - 1 ? (width ?? double.infinity) * 0.6 : width,
            height: height,
            borderRadius: 4,
          ),
          if (i < lines - 1) const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(DubeSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SkeletonCircle(size: 44),
              const SizedBox(width: DubeSpace.s12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  SkeletonBox(width: 140, height: 18),
                  SizedBox(height: 6),
                  SkeletonBox(width: 90, height: 12),
                ],
              ),
            ],
          ),
          const SizedBox(height: DubeSpace.s20),
          const SkeletonBox(height: 110, borderRadius: 18),
          const SizedBox(height: DubeSpace.s16),
          Row(
            children: const [
              Expanded(child: SkeletonBox(height: 72, borderRadius: 16)),
              SizedBox(width: DubeSpace.s12),
              Expanded(child: SkeletonBox(height: 72, borderRadius: 16)),
            ],
          ),
          const SizedBox(height: DubeSpace.s12),
          Row(
            children: const [
              Expanded(child: SkeletonBox(height: 72, borderRadius: 16)),
              SizedBox(width: DubeSpace.s12),
              Expanded(child: SkeletonBox(height: 72, borderRadius: 16)),
            ],
          ),
          const SizedBox(height: DubeSpace.s20),
          const SkeletonBox(width: 160, height: 18),
          const SizedBox(height: DubeSpace.s12),
          for (int i = 0; i < 4; i++) ...[
            Row(
              children: const [
                SkeletonCircle(size: 40),
                SizedBox(width: DubeSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(height: 14),
                      SizedBox(height: 6),
                      SkeletonBox(width: 120, height: 12),
                    ],
                  ),
                ),
                SizedBox(width: DubeSpace.s12),
                SkeletonBox(width: 60, height: 16),
              ],
            ),
            const SizedBox(height: DubeSpace.s12),
          ],
        ],
      ),
    );
  }
}

class CustomerListSkeleton extends StatelessWidget {
  const CustomerListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(DubeSpace.s16),
      itemCount: 6,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: DubeSpace.s12),
          child: Row(
            children: const [
              SkeletonCircle(size: 48),
              SizedBox(width: DubeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 150, height: 16),
                    SizedBox(height: 6),
                    SkeletonBox(width: 110, height: 12),
                  ],
                ),
              ),
              SkeletonBox(width: 70, height: 16),
            ],
          ),
        );
      },
    );
  }
}

class TransactionListSkeleton extends StatelessWidget {
  const TransactionListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(DubeSpace.s16),
      itemCount: 6,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: DubeSpace.s12),
          child: Row(
            children: const [
              SkeletonCircle(size: 40),
              SizedBox(width: DubeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 14),
                    SizedBox(height: 6),
                    SkeletonBox(width: 130, height: 12),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SkeletonBox(width: 60, height: 14),
                  SizedBox(height: 6),
                  SkeletonBox(width: 50, height: 12),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class InventoryListSkeleton extends StatelessWidget {
  const InventoryListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(DubeSpace.s16),
      itemCount: 6,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: DubeSpace.s12),
          child: Row(
            children: const [
              SkeletonBox(width: 48, height: 48, borderRadius: 12),
              SizedBox(width: DubeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 14),
                    SizedBox(height: 6),
                    SkeletonBox(width: 100, height: 12),
                  ],
                ),
              ),
              SkeletonBox(width: 50, height: 14),
            ],
          ),
        );
      },
    );
  }
}

class ReportsSkeleton extends StatelessWidget {
  const ReportsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(DubeSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(width: 180, height: 20),
          const SizedBox(height: DubeSpace.s16),
          const SkeletonBox(height: 90, borderRadius: 16),
          const SizedBox(height: DubeSpace.s12),
          const SkeletonBox(height: 90, borderRadius: 16),
          const SizedBox(height: DubeSpace.s12),
          const SkeletonBox(height: 90, borderRadius: 16),
          const SizedBox(height: DubeSpace.s20),
          const SkeletonBox(width: 140, height: 18),
          const SizedBox(height: DubeSpace.s12),
          for (int i = 0; i < 4; i++) ...[
            Row(
              children: const [
                Expanded(child: SkeletonBox(height: 14)),
                SizedBox(width: DubeSpace.s12),
                SkeletonBox(width: 60, height: 14),
              ],
            ),
            const SizedBox(height: DubeSpace.s10),
          ],
        ],
      ),
    );
  }
}