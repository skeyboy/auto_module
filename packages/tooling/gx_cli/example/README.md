# Build a two-tab app

From a parent directory with Flutter and `gx` on PATH:

```sh
gx create shop_demo --layout workspace --apps mobile,desktop
cd shop_demo
gx add module catalog
gx add module profile
gx add page catalog.home --tab Home
gx add page profile.account --tab Account --guard signed_in
gx add page profile.login --login
gx add page profile.order --path '/orders/:id' --param id:int --query 'source:String?'
gx generate
gx doctor --check
cd apps/desktop
flutter run -d macos
```

The host starts on Home. Account redirects anonymous users to the login scaffold. Implement your login UI and update `GxSession` after authentication. The two modules share the generated `shop_demo_contracts` package. On mobile use `apps/mobile` and a connected phone or simulator instead.
