//SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";

/**
 * @title A sample Raffle Contract
 * @author Ave
 * @notice This contract is for creating a sample raffle
 * @dev  Implements Chainlink VRFv2.5
 */

contract Raffle is VRFConsumerBaseV2Plus {
    /**Errors */
    error Raffle__SendMoreToEnterRaffle();
    error Raffle__TransferFailed();
    error Raffle__RaffleNotOpen();
    error Raffle__UpkeepNotNeeded(
        uint256 balance,
        uint256 playersLength,
        uint256 raffleState //start as open
    );

    /**Type Declaration*/
    enum RaffleState {
        OPEN, //0
        CALCULATING //1
    }

    /**State Declaration */
    uint16 private constant REQUEST_CONFIRMATIONS = 3;
    uint32 private constant NUM_WORDS = 1;
    uint256 private immutable I_ENTRANCE_FEE; //immutable as in fixed
    uint256 private immutable I_INTERVAL;
    bytes32 private immutable I_KEYHASH;
    uint256 private immutable I_SUBSCRIPTIONID;
    uint32 private immutable I_CALLBACKGASLIMIT;
    address payable[] private sPlayers;
    uint256 private sLastTimeStamp;
    address private sRecentWinner;
    RaffleState private sRaffleState;

    /**Events */
    event RaffleEntered(address indexed player);
    event WinnerPicked(address indexed winner);
    event RequestedRaffleWinner(uint256 indexed requestId);

    constructor(
        uint256 entranceFee,
        uint256 interval,
        address vrfCoordinator,
        bytes32 gasLane,
        uint256 subsId,
        uint32 callbackGasLimit
    ) VRFConsumerBaseV2Plus(vrfCoordinator) {
        //setting value at deployment
        I_ENTRANCE_FEE = entranceFee;
        //@dev The duration of the lottery in seconds
        I_INTERVAL = interval;
        I_KEYHASH = gasLane;
        I_SUBSCRIPTIONID = subsId;
        I_CALLBACKGASLIMIT = callbackGasLimit;

        sRaffleState = RaffleState.OPEN;
        sLastTimeStamp = block.timestamp;
    }

    function enterRaffle() external payable {
        // require(msg.value >= I_ENTRANCE_FEE,"Not Enough ETH sent!"); //Not much gas efficient
        if (msg.value < I_ENTRANCE_FEE) {
            revert Raffle__SendMoreToEnterRaffle();
        }
        if (sRaffleState != RaffleState.OPEN) {
            revert Raffle__RaffleNotOpen();
        }
        sPlayers.push(payable(msg.sender));

        emit RaffleEntered(msg.sender);
    }

    /**
     * @dev This is the function that the Chainlink nodes will call to see
     * if the lottery is ready to have a winner picked.
     * The following should be true in order for upkeepNeeded to be true:
     * 1. The time interval has passed between raffle runs
     * 2. The lottery is open
     * 3. The contract has ETH
     * 4. Implicitly, your subscription has LINK
     * @param - ignored
     * @return upkeepNeeded - true if its time to restart hte lottery
     * @return
     */

    function checkUpkeep(
        // keep checking if its time to start the lottery
        bytes memory /*checkData*/
    ) public view returns (bool upkeepNeeded, bytes memory /*performData*/) {
        bool timeHasPassed = ((block.timestamp - sLastTimeStamp) >= I_INTERVAL);
        bool isLotteryOpen = sRaffleState == RaffleState.OPEN;
        bool hasBalance = address(this).balance > 0;
        bool hasPlayers = sPlayers.length > 0;

        upkeepNeeded =
            timeHasPassed &&
            isLotteryOpen &&
            hasBalance &&
            hasPlayers;
        return (upkeepNeeded, "");
    }

    //Get Random Number, Use that number to pick a player, be automatically called after picking a winner
    function performUpkeep(bytes calldata /* performData */) external {
        //checks
        (bool upkeepNeeded, ) = checkUpkeep("");
        if (!upkeepNeeded) {
            revert Raffle__UpkeepNotNeeded(
                address(this).balance,
                sPlayers.length,
                uint256(sRaffleState)
            );
        }

        sRaffleState = RaffleState.CALCULATING;

        //Gettin a random number - 1. Request RNG from chainlink vrf 2. Get RNG
        VRFV2PlusClient.RandomWordsRequest memory request = VRFV2PlusClient
            .RandomWordsRequest({
                keyHash: I_KEYHASH, //gas price
                subId: I_SUBSCRIPTIONID,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: I_CALLBACKGASLIMIT, //gas limit
                numWords: NUM_WORDS,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    // Set nativePayment to true to pay for VRF requests with Sepolia ETH instead of LINK
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                )
            });
        uint256 requestId = s_vrfCoordinator.requestRandomWords(request);
        emit RequestedRaffleWinner(requestId);
    }

    //CEI(More Gas Efficient)
    function fulfillRandomWords(
        uint256 requestId,
        uint256[] calldata randomWords
    ) internal override {
        //Checks - requires, conditionals etc

        //Effect(Internal Contract State)
        uint256 indexOfWinner = randomWords[0] % sPlayers.length;
        address payable recentWinner = sPlayers[indexOfWinner];
        sRecentWinner = recentWinner;
        sRaffleState = RaffleState.OPEN;
        sPlayers = new address payable[](0); //Resets the Array
        sLastTimeStamp = block.timestamp;
        emit WinnerPicked(sRecentWinner);

        //Interactions(External Contract Interactions)
        (bool success, ) = recentWinner.call{value: address(this).balance}("");
        if (!success) {
            revert Raffle__TransferFailed();
        }
    }

    /**Getter Functions*/
    function getEntranceFee() external view returns (uint256) {
        return I_ENTRANCE_FEE;
    }

    function getRaffleState() external view returns (RaffleState) {
        return sRaffleState;
    }

    function getPlayers(
        uint256 indexOfPlayers
    ) external view returns (address) {
        return sPlayers[indexOfPlayers];
    }

    function getLastTimeStamp() external view returns(uint256){
        return sLastTimeStamp;
    }

    function getRecentWinner() external view returns (address){
        return sRecentWinner;
    }
}
