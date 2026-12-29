## 0.2.0

- Restore changed, deleted and newly created entries after a failed operation.
- Debounce source changes, drain builds on SIGINT and allow output-only rollback during watch.
- Ignore .gxnet.dart and .gxnet.json outputs when watching and restore them on failed output transactions.
