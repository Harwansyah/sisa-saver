// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { MockCallbackProxy } from "reactive-test-lib/mock/MockCallbackProxy.sol";
import { SisaVault } from "../src/SisaVault.sol";
import { SisaReactive } from "../src/SisaReactive.sol";
import { SisaExecutor } from "../src/SisaExecutor.sol";

/// @notice Minimal stand-in for the Reactive system contract, etched at the
///         real Omni system address (0x8888...) so the reactive contract's
///         subscribe() and requestCallbackV_1_0() calls land somewhere that
///         records them. The installed reactive-test-lib only mocks the
///         legacy system contract, so this covers the Omni path.
contract MockSystemOmni {
    struct CallbackRequest {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    CallbackRequest[] public callbackRequests;
    uint256 public subscribeCalls;

    receive() external payable {}

    function debt(address) external pure returns (uint256) {
        return 0;
    }

    function subscribe(uint256, address, uint256, uint256, uint256, uint256) external {
        subscribeCalls += 1;
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function requestCallback(ISystemContract.CallbackVersion, bytes memory) external {}

    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory config_) external {
        callbackRequests.push(
            CallbackRequest({
                chainId: config_.chainId,
                recipient: config_.recipient,
                gasLimit: config_.gasLimit,
                payload: config_.payload
            })
        );
    }

    function callbackRequestCount() external view returns (uint256) {
        return callbackRequests.length;
    }
}

contract SisaSaverTest is Test {
    address internal constant SYSTEM_ADDR = 0x8888888888888888888888888888888888888888;
    uint256 internal constant BASE_SEPOLIA = 84532;

    SisaVault internal vault;
    SisaReactive internal reactive;
    SisaExecutor internal executor;
    MockCallbackProxy internal proxy;

    address internal user = address(0xA11CE);
    address internal savings = address(0x5A1E);

    bytes32 internal depositTopic0;

    function setUp() public {
        // Etch the mock system contract at the real Omni system address.
        MockSystemOmni mockImpl = new MockSystemOmni();
        vm.etch(SYSTEM_ADDR, address(mockImpl).code);

        depositTopic0 = keccak256("DepositReceived(address,uint256,uint256,uint256)");

        vault = new SisaVault();
        reactive = new SisaReactive{ value: 0.01 ether }(
            BASE_SEPOLIA,
            address(vault),
            uint256(depositTopic0),
            BASE_SEPOLIA
        );
        proxy = new MockCallbackProxy();
        executor = new SisaExecutor{ value: 0.01 ether }(
            IPayable(payable(address(proxy))),
            address(reactive),
            address(vault)
        );

        vault.setExecutor(address(executor));
        reactive.setExecutor(address(executor));

        vm.deal(user, 10 ether);
        vm.deal(address(vault), 0);
    }

    function _depositLog(address user_, uint256 amount_, uint256 newBalance_, uint256 keep_)
        internal
        view
        returns (IReactive.LogRecord memory)
    {
        return
            IReactive.LogRecord({
                chainId: BASE_SEPOLIA,
                contractAddress: address(vault),
                topic0: uint256(depositTopic0),
                topic1: uint256(uint160(user_)),
                topic2: 0,
                topic3: 0,
                data: abi.encode(amount_, newBalance_, keep_),
                blockNumber: block.number,
                opCode: 2,
                blockHash: 0,
                txHash: 0,
                logIndex: 0
            });
    }

    function _deliverCallback(uint256 requestIndex) internal {
        MockSystemOmni sys = MockSystemOmni(payable(SYSTEM_ADDR));
        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = sys.callbackRequests(requestIndex);
        chainId;
        // Route through the mock proxy so the reactive address is injected
        // into the payload's first argument, exactly like the real network.
        (bool ok, ) = proxy.executeCallback(recipient, payload, gasLimit, address(reactive));
        require(ok, "callback call failed");
    }

    function testDepositAboveKeepSweepsExcess() public {
        vm.prank(user);
        vault.configure(0.01 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.05 ether }();

        assertEq(vault.balanceOf(user), 0.05 ether);

        vm.prank(SYSTEM_ADDR);
        reactive.react(_depositLog(user, 0.05 ether, 0.05 ether, 0.01 ether));

        assertEq(reactive.totalSweeps(), 1);
        assertEq(reactive.totalSwept(), 0.04 ether);
        assertEq(reactive.sweptOf(user), 0.04 ether);

        MockSystemOmni sys = MockSystemOmni(payable(SYSTEM_ADDR));
        assertEq(sys.callbackRequestCount(), 1);

        uint256 savingsBefore = savings.balance;
        _deliverCallback(0);
        assertEq(savings.balance - savingsBefore, 0.04 ether);
        assertEq(vault.balanceOf(user), 0.01 ether);
    }

    function testDepositBelowKeepRequestsNothing() public {
        vm.prank(user);
        vault.configure(0.05 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.02 ether }();

        vm.prank(SYSTEM_ADDR);
        reactive.react(_depositLog(user, 0.02 ether, 0.02 ether, 0.05 ether));

        assertEq(reactive.totalSweeps(), 0);
        MockSystemOmni sys = MockSystemOmni(payable(SYSTEM_ADDR));
        assertEq(sys.callbackRequestCount(), 0);
    }

    function testExecutorClampsStaleCallback() public {
        vm.prank(user);
        vault.configure(0.01 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.05 ether }();

        vm.prank(SYSTEM_ADDR);
        reactive.react(_depositLog(user, 0.05 ether, 0.05 ether, 0.01 ether));

        // User withdraws 0.03 ether before the callback lands: real excess
        // is now only 0.01 ether, not the 0.04 requested.
        vm.prank(user);
        vault.withdraw(0.03 ether);

        uint256 savingsBefore = savings.balance;
        _deliverCallback(0);
        assertEq(savings.balance - savingsBefore, 0.01 ether);
        assertEq(vault.balanceOf(user), 0.01 ether);
    }

    function testOnlyExecutorCanRelease() public {
        vm.prank(user);
        vault.configure(0.01 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.05 ether }();

        vm.prank(user);
        vm.expectRevert(SisaVault.OnlyExecutor.selector);
        vault.release(user, 0.01 ether);
    }

    function testCallbackRequiresProxyAndSender() public {
        vm.prank(user);
        vault.configure(0.01 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.05 ether }();

        // Direct call, not via the proxy: must revert.
        vm.expectRevert();
        executor.sweepCallback(address(reactive), user, 0.04 ether);

        // Via the proxy but with a wrong reactive sender: must revert.
        vm.prank(address(proxy));
        vm.expectRevert();
        executor.sweepCallback(address(0xDEAD), user, 0.04 ether);
    }

    function testWithdrawKeepsWorking() public {
        vm.prank(user);
        vault.configure(0.01 ether, savings);
        vm.prank(user);
        vault.deposit{ value: 0.05 ether }();

        vm.prank(user);
        vault.withdraw(0.02 ether);
        assertEq(vault.balanceOf(user), 0.03 ether);
        assertEq(user.balance, 10 ether - 0.05 ether + 0.02 ether);
    }
}
