import 'package:flutter/material.dart';

class HotelsPage extends StatelessWidget {
  final List<Map<String, String>> hotels = [
    {
      'name': 'Sharm El Shikh',
      'image': 'https://i.imgur.com/1.jpg',
    },
    {
      'name': 'Alexandria',
      'image': 'https://i.imgur.com/2.jpg',
    },
    {
      'name': 'Dahab',
      'image': 'https://i.imgur.com/3.jpg',
    },
    {
      'name': 'Marasy',
      'image': 'https://i.imgur.com/4.jpg',
    },
    {
      'name': 'Nile',
      'image': 'https://i.imgur.com/5.jpg',
    },
    {
      'name': 'Aswan',
      'image': 'https://i.imgur.com/6.jpg',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),

            /// Title Bar
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.blue.shade900,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Center(
                child: Text(
                  "Available Hotels",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            /// Hotels Grid
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 15,
                  childAspectRatio: 0.78,
                ),
                itemCount: hotels.length,
                itemBuilder: (context, index) {
                  return HotelCard(
                    name: hotels[index]['name']!,
                    imageUrl: hotels[index]['image']!,
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}

class HotelCard extends StatelessWidget {
  final String name;
  final String imageUrl;

  const HotelCard({
    required this.name,
    required this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: Colors.grey.shade200,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            /// Image
            Positioned.fill(
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
              ),
            ),

            /// Name Label
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade900,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}
