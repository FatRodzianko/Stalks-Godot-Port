class_name VouchingTransport
extends EnetTransport
## An ENet connection that knows who each arrival is, the way Steam does. It
## answers with `accounts` in the order peers arrive, whatever they claim.
##
## Lives outside tests/unit so GUT does not scan it. It stands in for
## `SteamTransport.account_of`, which needs a live Steam connection (D447).

var accounts: Array[int] = []


func account_of(_peer: MultiplayerPeer, _peer_id: int, _claimed: int) -> int:
	if accounts.is_empty():
		return 0
	return accounts.pop_front()
