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
}

contract RejectEther {
    receive() external payable {
        revert("I reject ETH");
    }
}
