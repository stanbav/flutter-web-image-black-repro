// A scrolling list of cards, each a photo with a small caption strip beneath
// it, using a fixed thumbnail height with no width given so that only one
// decode axis is hinted. This shape matches the kind of list in which the
// failure shows up in practice.
//
// Every record below is generated arithmetically. Nothing here comes from, or
// refers to, any real application or dataset.

import 'package:flutter/material.dart';

/// Generated placeholder records, so the list has plausible text under each
/// thumbnail without carrying any meaning.
class MockRecord {
  const MockRecord({required this.reference, required this.title, required this.detail});

  final String reference;
  final String title;
  final String detail;

  static const _titles = <String>[
    'Alpha',
    'Bravo',
    'Charlie',
    'Delta',
    'Echo',
    'Foxtrot',
    'Golf',
    'Hotel',
  ];

  static List<MockRecord> generate(int count) => List<MockRecord>.generate(count, (index) {
    return MockRecord(
      reference: 'REF-${(1000 + index * 7)}',
      title: '${_titles[index % _titles.length]} ${index ~/ _titles.length}',
      detail: 'placeholder caption line',
    );
  });
}

/// The thumbnail height used by each card. Only the height is passed to the
/// image widget, which is what makes the decode hint single-axis.
const double kThumbnailHeight = 60;

class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.record, required this.image});

  final MockRecord record;

  /// The image widget under test, built by the caller so every load path can be
  /// exercised through the identical layout.
  final Widget image;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD8D8D8)),
        color: Colors.white,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: kThumbnailHeight, child: image),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  record.reference,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  record.title,
                  style: const TextStyle(fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  record.detail,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF6B6B6B)),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
