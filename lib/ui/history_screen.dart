import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/production_record.dart';
import '../utils.dart';
import 'widgets.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('История операций')),
        body: Consumer<AppStore>(
          builder: (context, store, _) {
            if (store.loading) return const Center(child: CircularProgressIndicator());
            if (store.records.isEmpty) {
              return const EmptyState(
                icon: Icons.history,
                title: 'Операций пока нет',
                subtitle: 'Здесь появятся факты производства и списания материалов.',
              );
            }

            final totalCost = store.records.fold(0.0, (sum, r) => sum + r.cost);
            final totalSale = store.records.fold(0.0, (sum, r) => sum + r.salePrice);
            final totalProfit = totalSale - totalCost;

            return Column(
              children: [
                Card(
                  color: const Color(0xFF172126),
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _Summary(text: 'Себестоимость', value: money(totalCost)),
                        _Summary(text: 'Продажи', value: money(totalSale)),
                        _Summary(
                          text: 'Прибыль',
                          value: money(totalProfit),
                          color: totalProfit >= 0 ? Colors.greenAccent : Colors.redAccent,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    itemCount: store.records.length,
                    itemBuilder: (context, index) =>
                        _RecordTile(record: store.records[index]),
                  ),
                ),
              ],
            );
          },
        ),
      );
}

class _Summary extends StatelessWidget {
  final String text;
  final String value;
  final Color? color;

  const _Summary({required this.text, required this.value, this.color});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(text, style: const TextStyle(fontSize: 12, color: Colors.white60)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w800, color: color ?? Colors.white),
          ),
        ],
      );
}

class _RecordTile extends StatelessWidget {
  final ProductionRecord record;

  const _RecordTile({required this.record});

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xFF172126),
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: ExpansionTile(
          iconColor: Theme.of(context).colorScheme.primary,
          collapsedIconColor: Colors.white60,
          leading: CircleAvatar(
            child: Text('${record.quantity}'),
          ),
          title: Text(record.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            '${dateTimeStr(record.createdAt)}  •  Себест. ${money(record.cost)}  •  Прибыль ${money(record.profit)}',
            style: const TextStyle(fontSize: 12, color: Colors.white60),
          ),
          children: [
            if (record.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Материалы не списаны', style: TextStyle(color: Colors.white60)),
              )
            else
              ...record.items.map(
                (item) => ListTile(
                  dense: true,
                  title: Text(item.materialName),
                  subtitle: Text(
                    '${fmt(item.quantity)} ${item.unit} × ${money(item.price)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Text(money(item.amount)),
                ),
              ),
          ],
        ),
      );
}
