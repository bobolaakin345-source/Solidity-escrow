// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {Test} from "forge-std/Test.sol";
import {Escrow} from "../src/Escrow.sol";

contract EscrowTest is Test {
    Escrow escrow;

    address buyer = makeAddr("buyer");
    address seller = makeAddr("seller");
    address arbiter = makeAddr("arbiter");

    function setUp() public {
        escrow = new Escrow(buyer, seller, arbiter);
    }

    function testConstructorSetsCorrectAddresses() public view {
        assertEq(escrow.buyer(), buyer);
        assertEq(escrow.seller(), seller);
        assertEq(escrow.arbiter(), arbiter);
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Created));
    }

    function testConstructorRejectsZeroAddresses() public {
        vm.expectRevert("Invalid addresses");
        new Escrow(address(0), seller, arbiter);

        vm.expectRevert("Invalid addresses");
        new Escrow(buyer, address(0), arbiter);

        vm.expectRevert("Invalid addresses");
        new Escrow(buyer, seller, address(0));
    }

    function testConstructorRejectsDuplicateAddresses() public {
        address dup = makeAddr("dup");
        address other = makeAddr("other");

        vm.expectRevert("Addresses must be unique");
        new Escrow(dup, dup, other);
    }

    function testBuyerCanFundEscrow() public {
        vm.deal(buyer, 1 ether);

        vm.prank(buyer);
        escrow.fund{value: 1 ether}();

        // Check recorded deposit
        assertEq(escrow.amountDeposited(), 1 ether);

        // Check ETH held by the contract
        assertEq(address(escrow).balance, 1 ether);

        // Check escrow status
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Funded));
    }

    function testNonBuyerCannotFund() public {
        vm.deal(seller, 1 ether);
        vm.prank(seller);
        vm.expectRevert("Only buyer can fund");
        escrow.fund{value: 1 ether}();
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Created));
    }

    function testCannotFundWithZeroETH() public {
        vm.prank(buyer);
        vm.expectRevert(bytes("Must send ETH"));
        escrow.fund{value: 0}();

        assertEq(uint256(escrow.status()), uint256(Escrow.State.Created));
    }

    function testBuyerCannotFundTwice() public {
        vm.deal(buyer, 2 ether);
        vm.prank(buyer);
        escrow.fund{value: 1 ether}();

        vm.prank(buyer);
        vm.expectRevert("Already funded or closed");
        escrow.fund{value: 1 ether}();
        assertEq(escrow.amountDeposited(), 1 ether);
        assertEq(address(escrow).balance, 1 ether);
    }

    function testBuyerCanReleaseFunds() public {
        vm.deal(buyer, 1 ether);
        vm.prank(buyer);
        escrow.fund{value: 1 ether}();

        uint256 sellerBalanceBefore = seller.balance;

        vm.prank(buyer);
        escrow.releaseFunds();

        assertEq(uint256(escrow.status()), uint256(Escrow.State.Completed));
        assertEq(escrow.amountDeposited(), 0);
        assertEq(seller.balance, sellerBalanceBefore + 1 ether);
        assertEq(address(escrow).balance, 0);
    }

    function testNonBuyerCannotReleaseFunds() public {
        vm.deal(buyer, 1 ether);
        vm.prank(buyer);
        escrow.fund{value: 1 ether}();

        vm.prank(seller);
        vm.expectRevert("Only buyer can release funds");
        escrow.releaseFunds();
        assertEq(address(escrow).balance, 1 ether);
        assertEq(escrow.amountDeposited(), 1 ether);
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Funded));
    }

    function testCannotReleaseFundsBeforeFunded() public {
        vm.prank(buyer);
        vm.expectRevert("In funded state");
        escrow.releaseFunds();
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Created));
        assertEq(address(escrow).balance, 0);
        assertEq(escrow.amountDeposited(), 0);
    }

    function testCannotReleaseFundsTwice() public {
        vm.deal(buyer, 1 ether);

        vm.prank(buyer);
        escrow.fund{value: 1 ether}();

        uint256 sellerBalanceBefore = seller.balance;

        // First release succeeds
        vm.prank(buyer);
        escrow.releaseFunds();

        // Second release must revert
        vm.prank(buyer);
        vm.expectRevert("In funded state");
        escrow.releaseFunds();

        // Verify funds were released only once
        assertEq(seller.balance, sellerBalanceBefore + 1 ether);
        assertEq(address(escrow).balance, 0);
        assertEq(escrow.amountDeposited(), 0);
        assertEq(uint256(escrow.status()), uint256(Escrow.State.Completed));
    }

    function testReleaseFundsRevertIfSellerRejectsETH() public {
        RejectEther badSeller = new RejectEther();
        Escrow badEscrow = new Escrow(buyer, address(badSeller), arbiter);

        vm.deal(buyer, 1 ether);
        vm.prank(buyer);
        badEscrow.fund{value: 1 ether}();

        vm.prank(buyer);
        vm.expectRevert("Transfer failed");
        badEscrow.releaseFunds();

        assertEq(address(badEscrow).balance, 1 ether);
        assertEq(badEscrow.amountDeposited(), 1 ether);
        assertEq(uint256(badEscrow.status()), uint256(Escrow.State.Funded));
    }

    function testSellerCanRaiseDispute() public {
        vm.deal(buyer, 1 ether);
        Escrow localEscrow = new Escrow(buyer, address(this), arbiter);

        vm.prank(buyer);
        localEscrow.fund{value: 1 ether}();

        // Seller raises dispute
        localEscrow.raiseDispute();
        assertEq(uint256(localEscrow.status()), uint256(Escrow.State.Disputed));
        assertEq(localEscrow.amountDeposited(), 1 ether);
        assertEq(address(localEscrow).balance, 1 ether);
    }

    function testUnauthorizedAddressCannotRaiseDispute() public {
        vm.deal(buyer, 1 ether);
        Escrow localEscrow = new Escrow(buyer, address(this), arbiter);

        vm.prank(buyer);
        localEscrow.fund{value: 1 ether}();

        // Unauthorized address tries to raise dispute
        address unauthorized = makeAddr("unauthorized");
        vm.prank(unauthorized);
        vm.expectRevert("Only buyer or seller can raise dispute");
        localEscrow.raiseDispute();
    }

    function testBuyerCanRaiseDispute() public {
        // Your implementation
        vm.deal(buyer, 1 ether);
        Escrow localEscrow = new Escrow(buyer, address(this), arbiter);

        vm.prank(buyer);
        localEscrow.fund{value: 1 ether}();
        vm.prank(buyer);
        localEscrow.raiseDispute();
        assertEq(uint256(localEscrow.status()), uint256(Escrow.State.Disputed));
        assertEq(localEscrow.amountDeposited(), 1 ether);
        assertEq(address(localEscrow).balance, 1 ether);
    }

    function _disputedEscrow(address sellerAddr) internal returns (Escrow e) {
        vm.deal(buyer, 1 ether);
        e = new Escrow(buyer, sellerAddr, arbiter);
        vm.prank(buyer);
        e.fund{value: 1 ether}();
        vm.prank(buyer);
        e.raiseDispute();
    }

    function testCannotRaiseDisputeTwice() public {
        Escrow e = _disputedEscrow(makeAddr("seller"));
        vm.prank(buyer);
        vm.expectRevert("Not funded");
        e.raiseDispute();
    }

    function testCannotRaiseDisputeBeforeFunding() public {
        Escrow e = new Escrow(buyer, makeAddr("seller"), arbiter);
        vm.prank(buyer);
        vm.expectRevert("Not funded");
        e.raiseDispute();
    }

    function testCannotRaiseDisputeAfterRelease() public {
        address sellerAddr = makeAddr("seller");
        vm.deal(buyer, 1 ether);
        Escrow e = new Escrow(buyer, sellerAddr, arbiter);
        vm.startPrank(buyer);
        e.fund{value: 1 ether}();
        e.releaseFunds();
        vm.expectRevert("Not funded");
        e.raiseDispute();
        vm.stopPrank();
    }

    function testArbiterCanResolveToSeller() public {
        address sellerAddr = makeAddr("seller");
        Escrow e = _disputedEscrow(sellerAddr);
        vm.prank(arbiter);
        e.resolveToSeller();
        assertEq(uint256(e.status()), uint256(Escrow.State.Completed));
        assertEq(e.amountDeposited(), 0);
        assertEq(sellerAddr.balance, 1 ether);
        assertEq(address(e).balance, 0);
    }

    function testArbiterCanResolveToBuyer() public {
        Escrow e = _disputedEscrow(makeAddr("seller"));
        vm.prank(arbiter);
        e.resolveToBuyer();
        assertEq(uint256(e.status()), uint256(Escrow.State.Refunded));
        assertEq(e.amountDeposited(), 0);
        assertEq(buyer.balance, 1 ether);
        assertEq(address(e).balance, 0);
    }

    function testNonArbiterCannotResolve() public {
        address sellerAddr = makeAddr("seller");
        Escrow e = _disputedEscrow(sellerAddr);

        vm.prank(buyer);
        vm.expectRevert("Only arbiter can resolve");
        e.resolveToBuyer();

        vm.prank(sellerAddr);
        vm.expectRevert("Only arbiter can resolve");
        e.resolveToSeller();
    }

    function testCannotResolveWithoutDispute() public {
        vm.deal(buyer, 1 ether);
        Escrow e = new Escrow(buyer, makeAddr("seller"), arbiter);
        vm.prank(buyer);
        e.fund{value: 1 ether}();

        vm.prank(arbiter);
        vm.expectRevert("Not disputed");
        e.resolveToSeller();
    }

    function testCannotResolveTwice() public {
        Escrow e = _disputedEscrow(makeAddr("seller"));
        vm.startPrank(arbiter);
        e.resolveToSeller();
        vm.expectRevert("Not disputed");
        e.resolveToBuyer();
        vm.stopPrank();
    }

    function testResolveRevertsIfSellerRejectsETH() public {
        RejectEther rejecter = new RejectEther();
        Escrow e = _disputedEscrow(address(rejecter));
        vm.prank(arbiter);
        vm.expectRevert("Transfer failed");
        e.resolveToSeller();
        // state rolled back, arbiter can still refund the buyer
        assertEq(uint256(e.status()), uint256(Escrow.State.Disputed));
    }

    function testSellerCannotCallResolveToSeller() public {
        // Deploy malicious seller
        MaliciousSeller maliciousSeller = new MaliciousSeller(address(escrow));

        // Create escrow with malicious seller
        Escrow maliciousEscrow = new Escrow(buyer, address(maliciousSeller), arbiter);
        maliciousSeller.setEscrow(address(maliciousEscrow));

        // Buyer funds escrow
        vm.deal(buyer, 1 ether);
        vm.prank(buyer);
        maliciousEscrow.fund{value: 1 ether}();

        // Buyer raises dispute
        vm.prank(buyer);
        maliciousEscrow.raiseDispute();

        // Arbiter resolves dispute
        vm.prank(arbiter);
        maliciousEscrow.resolveToSeller();

        // Verify final state
        assertEq(uint256(maliciousEscrow.status()), uint256(Escrow.State.Completed));
        assertEq(maliciousEscrow.amountDeposited(), 0);
        assertEq(address(maliciousEscrow).balance, 0);
        assertEq(address(maliciousSeller).balance, 1 ether);
    }

    function testBuyerCannotReleaseFundsDuringRefund() public {
        MaliciousBuyer mb = new MaliciousBuyer(address(0));
        Escrow e = new Escrow(address(mb), seller, arbiter);
        mb.setEscrow(address(e));

        vm.deal(address(mb), 1 ether);
        vm.prank(address(mb));
        e.fund{value: 1 ether}();

        vm.prank(address(mb));
        e.raiseDispute();

        vm.prank(arbiter);
        e.resolveToBuyer();

        assertEq(uint256(e.status()), uint256(Escrow.State.Refunded));
        assertEq(e.amountDeposited(), 0);
        assertEq(address(e).balance, 0);
        assertEq(address(mb).balance, 1 ether);
    }

    function testCEIBlocksReentrantRelease() public {
        CEIMaliciousSeller attacker = new CEIMaliciousSeller(address(0));
        CEITestEscrow cei = new CEITestEscrow(address(attacker));
        attacker.setEscrow(address(cei));

        vm.deal(address(this), 1 ether);
        cei.fund{value: 1 ether}();

        // Extra ETH so a reentrant payout would succeed if the order were wrong
        vm.deal(address(cei), 3 ether);

        attacker.attack();

        assertTrue(attacker.reentryBlocked());
        assertEq(address(attacker).balance, 1 ether);
        assertEq(address(cei).balance, 2 ether);
        assertEq(cei.amountDeposited(), 0);
        assertEq(uint256(cei.status()), uint256(CEITestEscrow.State.Completed));
    }

    function testMaliciousSellerCannotResolveSameDisputeTwice() public {
        MaliciousSeller ms = new MaliciousSeller(address(0));
        Escrow e = new Escrow(buyer, address(ms), arbiter);
        ms.setEscrow(address(e));

        vm.deal(buyer, 1 ether);
        vm.prank(buyer);
        e.fund{value: 1 ether}();

        vm.prank(buyer);
        e.raiseDispute();

        vm.prank(arbiter);
        e.resolveToSeller();

        vm.prank(arbiter);
        vm.expectRevert("Not disputed");
        e.resolveToSeller();

        assertEq(address(ms).balance, 1 ether);
        assertEq(address(e).balance, 0);
    }
}

contract RejectEther {
    receive() external payable {
        revert("I reject ETH");
    }
}

contract MaliciousBuyer {
    Escrow public escrow;

    constructor(address _escrowAddress) {
        escrow = Escrow(_escrowAddress);
    }

    function attack() external {
        escrow.raiseDispute();
    }

    receive() external payable {
        if (msg.sender == address(escrow)) {
            try escrow.releaseFunds() {} catch {}
        }
    }

    function setEscrow(address _escrowAddress) external {
        escrow = Escrow(_escrowAddress);
    }
}

contract MaliciousSeller {
    Escrow public escrow;

    constructor(address _escrowAddress) {
        escrow = Escrow(_escrowAddress);
    }

    function setEscrow(address _e) external {
        escrow = Escrow(_e);
    }

    receive() external payable {
        if (msg.sender == address(escrow)) {
            try escrow.resolveToSeller() {} catch {}
        }
    }
}

contract CEITestEscrow {
    enum State {
        Created,
        Funded,
        Completed
    }

    address public immutable seller;
    uint256 public amountDeposited;
    State public status;

    constructor(address _seller) {
        seller = _seller;
    }

    function fund() external payable {
        require(status == State.Created, "Already funded");
        require(msg.value > 0, "Must send ETH");

        amountDeposited = msg.value;
        status = State.Funded;
    }

    function releaseFunds() external {
        require(status == State.Funded, "Not funded");

        uint256 amount = amountDeposited;

        // Effects: update state before sending ETH
        amountDeposited = 0;
        status = State.Completed;

        // Interaction: send ETH to seller
        (bool success,) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
    }
}

contract CEIMaliciousSeller {
    CEITestEscrow public escrow;
    bool public reentryBlocked;

    constructor(address _escrowAddress) {
        escrow = CEITestEscrow(_escrowAddress);
    }

    function setEscrow(address _escrowAddress) external {
        escrow = CEITestEscrow(_escrowAddress);
    }

    function attack() external {
        escrow.releaseFunds();
    }

    receive() external payable {
        if (msg.sender == address(escrow)) {
            (bool success,) = address(escrow).call(abi.encodeWithSignature("releaseFunds()"));

            reentryBlocked = !success;
        }
    }
}
