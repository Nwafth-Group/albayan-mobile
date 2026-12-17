// ============================================
// FILE: lib/fatures/cart/screens/cubit/cart_cubit.dart
// ============================================

import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../utils/helpers.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../../data/datasource/cart_remote_data_source.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/models/cart_model.dart';
import '../../utils/cart_events.dart';
import '../../../../utils/safe_emit.dart';

part 'cart_state.dart';

class CartCubit extends Cubit<CartState>
    with SafeEmitMixin<CartState> {
  final CartRemoteDataSource dataSource;

  StreamSubscription<void>? _cartChangesSub;

  CartCubit(this.dataSource) : super(const CartState()) {
    // Re-fetch the cart whenever an item is added from any screen.
    _cartChangesSub = CartEvents.changes.listen((_) => _refreshSilently());
  }

  @override
  Future<void> close() {
    _cartChangesSub?.cancel();
    _reconcileTimer?.cancel();
    return super.close();
  }

  Future<void> load() => _fetch();

  Future<void> refresh() => _fetch();

  Future<void> _fetch() async {
    // Guests have no cart: `/reader/cart` would answer 401, which signs the
    // app out and sends the guest back to the login screen.
    if (!SharedPrefHelper.isLoggedIn()) {
      emit(state.copyWith(status: CartStatus.empty, cart: CartModel.empty));
      return;
    }
    emit(state.copyWith(status: CartStatus.loading, error: null));
    try {
      final cart = await dataSource.getCart();
      emit(
        state.copyWith(
          status: cart.isEmpty ? CartStatus.empty : CartStatus.success,
          cart: cart,
        ),
      );
    } catch (e) {
      emit(state.copyWith(status: CartStatus.failure, error: e.toString()));
    }
  }

  Future<void>? _silentRefresh;

  /// A change was signalled while a refresh was in flight: that response
  /// may predate it, so fetch once more when it lands.
  bool _refreshAgain = false;

  /// Bumped whenever the cart is set locally (e.g. cleared after a paid
  /// order) so responses requested before that are dropped, not shown.
  int _generation = 0;

  Timer? _reconcileTimer;

  /// Re-fetches the cart without switching the screen to the full loading
  /// state — used after a mutation (remove item / coupon / a paid order) so
  /// the list stays on screen while the summary refreshes underneath it.
  /// Calls made while one is in flight don't start a parallel request; they
  /// make it fetch once more afterwards, so the last result is always fresh.
  Future<void> _refreshSilently() {
    final running = _silentRefresh;
    if (running != null) {
      _refreshAgain = true;
      return running;
    }
    return _silentRefresh = _runSilentRefreshes().whenComplete(
      () => _silentRefresh = null,
    );
  }

  Future<void> _runSilentRefreshes() async {
    do {
      _refreshAgain = false;
      await _doRefreshSilently();
    } while (_refreshAgain && !isClosed);
  }

  Future<void> _doRefreshSilently() async {
    if (!SharedPrefHelper.isLoggedIn()) return;
    final generation = _generation;
    try {
      final cart = await dataSource.getCart();
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: cart.isEmpty ? CartStatus.empty : CartStatus.success,
          cart: cart,
        ),
      );
    } catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(status: CartStatus.failure, error: e.toString()));
    }
  }

  /// DELETE /reader/cart/items/{id} — removes optimistically, rolls back and
  /// surfaces the error if the request fails.
  Future<void> removeItem(CartItemModel item) async {
    final previous = state.cart;
    final optimistic = previous.items.where((i) => i.id != item.id).toList();
    emit(
      state.copyWith(
        cart: CartModel(
          cartId: previous.cartId,
          itemsCount: optimistic.length,
          items: optimistic,
          couponCode: previous.couponCode,
          summary: previous.summary,
        ),
        status: optimistic.isEmpty ? CartStatus.empty : CartStatus.success,
      ),
    );

    try {
      await dataSource.removeItem(item.id);
      await _refreshSilently();
    } catch (e) {
      Helpers.showError(e.toString());
      emit(
        state.copyWith(
          cart: previous,
          status: previous.items.isEmpty
              ? CartStatus.empty
              : CartStatus.success,
        ),
      );
    }
  }

  /// Gift switch: sets every cart item to [isGift]
  /// (`PATCH /reader/cart/items/{id}/gift`). Flips the items right away, then
  /// reconciles with the server — on failure the refresh restores the real
  /// state (ApiService already showed the error).
  Future<void> setAllGift(bool isGift) async {
    if (state.updatingGift || state.cart.isEmpty) return;
    final previous = state.cart;
    emit(state.copyWith(
      updatingGift: true,
      cart: CartModel(
        cartId: previous.cartId,
        itemsCount: previous.itemsCount,
        items: [for (final i in previous.items) i.copyWith(isGift: isGift)],
        couponCode: previous.couponCode,
        summary: previous.summary,
      ),
    ));
    try {
      await dataSource.setAllItemsGift(isGift, cart: previous);
    } catch (_) {
      // Fall through to the refresh below.
    }
    await _refreshSilently();
    if (!isClosed) emit(state.copyWith(updatingGift: false));
  }

  /// POST /reader/cart/apply-coupon — returns an error message on failure,
  /// or null on success (the cart, including the applied coupon and the
  /// recalculated summary, is refreshed in place).
  Future<String?> applyCoupon(String code) async {
    try {
      await dataSource.applyCoupon(code);
      await _refreshSilently();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// POST /reader/cart/remove-coupon
  Future<String?> removeCoupon() async {
    try {
      await dataSource.removeCoupon();
      await _refreshSilently();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Called right after `POST /reader/cart/checkout` succeeds. A completed
  /// order should always leave the cart empty, so this clears it immediately
  /// (instead of waiting on a round trip) and then reconciles with the
  /// server in the background in case anything was left behind.
  ///
  /// Requests already in flight carry the pre-payment cart, so they're
  /// dropped; the cart is then re-fetched now and once more shortly after,
  /// in case the server finishes clearing it a moment later.
  void clearAfterCheckout() {
    _generation++;
    emit(state.copyWith(status: CartStatus.empty, cart: CartModel.empty));
    _refreshSilently();
    _reconcileTimer?.cancel();
    _reconcileTimer = Timer(const Duration(seconds: 3), () {
      if (!isClosed) _refreshSilently();
    });
  }
}
