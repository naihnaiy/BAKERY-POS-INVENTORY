import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://gvyqygdakyufujgsbfgt.supabase.co',
    anonKey: 'REMOVED',
  );
   
   try {
    final supabase = Supabase.instance.client;
    final response = await supabase.from('categories').select().limit(1);
    print('✅ Supabase connected! Response: $response');
  } catch (e) {
    print('❌ Supabase connection failed: $e');
  }
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Supabase Flutter Demo',
      home: HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  final supabase = Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Supabase Demo')),
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            final response = await supabase.from('your_table').select().execute();
            print(response.data);
          },
          child: Text('Fetch Data'),
        ),
      ),
    );
  }
}