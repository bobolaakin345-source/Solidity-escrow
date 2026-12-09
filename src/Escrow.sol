// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

contract Escrow {
    enum State {
        Created,
        Funded,
        Completed,
        Refunded,
        Disputed
    }

    address public immutable buyer;
    address public immutable seller;
    address public immutable arbiter;
    uint256 public amountDeposited;
    State public status = State.Created;

    constructor(address _buyer, address _seller, address _arbiter) {
        require(_buyer != address(0) && _seller != address(0) && _arbiter != address(0), "Invalid addresses");
        require(_buyer != _seller && _buyer != _arbiter && _seller != _arbiter, "Addresses must be unique");

        buyer = _buyer;
        seller = _seller;
        arbiter = _arbiter;
    }

    function fund() external payable {
        require(msg.sender == buyer, "Only buyer can fund");
        require(status == State.Created, "Already funded or closed");
        require(msg.value > 0, "Must send ETH");

        amountDeposited = msg.value;
        status = State.Funded;
    }

    function releaseFunds() external {
        require(msg.sender == buyer, "Only buyer can release funds");
        require(status == State.Funded, "In funded state");
        require(amountDeposited > 0, "No funds to release");
        uint256 amount = amountDeposited;
        amountDeposited = 0;

        status = State.Completed;
        (bool success,) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
    }

    function raiseDispute() public {
        require(msg.sender == buyer || msg.sender == seller, "Only buyer or seller can raise dispute");
        require(status == State.Funded, "Not funded");
        status = State.Disputed;
    }

    function resolveToSeller() external {
        require(msg.sender == arbiter, "Only arbiter can resolve");
        require(status == State.Disputed, "Not disputed");
        uint256 amount = amountDeposited;
        amountDeposited = 0;
        status = State.Completed;
        (bool success,) = payable(seller).call{value: amount}("");
        require(success, "Transfer failed");
    }

    function resolveToBuyer() external {
        require(msg.sender == arbiter, "Only arbiter can resolve");
        require(status == State.Disputed, "Not disputed");
        uint256 amount = amountDeposited;
        amountDeposited = 0;
        status = State.Refunded;
        (bool success,) = payable(buyer).call{value: amount}("");
        require(success, "Transfer failed");
    }
}
