// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/**
 * @title Campaign
 * @dev 개별 기부 캠페인 컨트랙트 (Upgradeable)
 * @notice 목표 금액 달성 시 수혜자에게 자동 송금, 실패 시 환불 가능
 */
contract Campaign is Initializable, ReentrancyGuardUpgradeable {
    using SafeERC20 for IERC20;

    // ========== 상태 변수 ==========
    address public beneficiary;          // 수혜자 지갑 주소
    uint256 public goal;                 // 목표 금액
    uint256 public deadline;             // 마감 시간 (0이면 무기한)
    uint256 public raised;               // 모금된 금액
    address public acceptedToken;        // 허용 토큰 주소 (address(0)이면 ETH)
    bool public paidOut;                 // 출금 완료 여부
    uint256 public platformFeeRate;      // 플랫폼 수수료율 (basis points, 예: 250 = 2.5%)
    address public platformFeeRecipient; // 플랫폼 수수료 수령 주소

    // 환불을 위한 기부자별 기부 금액 추적
    mapping(address => uint256) public contributions;
    address[] private donors;                 // 기부자 목록 (배치 환불용)
    mapping(address => bool) private donorRegistered;
    uint256 public refundCursor;              // 다음 배치 환불 시작 인덱스

    // ========== 저장소 갭 (향후 업그레이드를 위한 공간 확보) ==========
    uint256[39] private __gap;

    // ========== 이벤트 ==========
    event Donated(address indexed donor, uint256 amount, uint256 timestamp);
    event GoalReached(uint256 total, uint256 timestamp);
    event PaidOut(address indexed beneficiary, uint256 amount, uint256 platformFee, uint256 timestamp);
    event Refunded(address indexed donor, uint256 amount, uint256 timestamp);
    event RefundBatchProcessed(uint256 processedCount, uint256 nextCursor, uint256 timestamp);

    // ========== 에러 정의 ==========
    error DeadlinePassed();
    error GoalNotReached();
    error GoalAlreadyReached();
    error AlreadyPaidOut();
    error NoContribution();
    error TransferFailed();
    error InvalidToken();
    error ZeroAmount();
    error InvalidBeneficiary();
    error InvalidGoal();
    error InvalidBatchSize();
    error AllRefundsProcessed();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // ========== 초기화 ==========
    /**
     * @dev 클론 패턴을 위한 초기화 함수
     * @param _beneficiary 수혜자 주소
     * @param _goal 목표 금액
     * @param _deadline 마감 시간 (0이면 무기한)
     * @param _acceptedToken 허용 토큰 주소 (address(0)이면 네이티브 ETH)
     * @param _platformFeeRate 플랫폼 수수료율 (basis points)
     * @param _platformFeeRecipient 플랫폼 수수료 수령 주소
     */
    function initialize(
        address _beneficiary,
        uint256 _goal,
        uint256 _deadline,
        address _acceptedToken,
        uint256 _platformFeeRate,
        address _platformFeeRecipient
    ) external initializer {
        if (_beneficiary == address(0)) revert InvalidBeneficiary();
        if (_goal == 0) revert InvalidGoal();

        __ReentrancyGuard_init();

        beneficiary = _beneficiary;
        goal = _goal;
        deadline = _deadline;
        acceptedToken = _acceptedToken;
        platformFeeRate = _platformFeeRate;
        platformFeeRecipient = _platformFeeRecipient;
    }

    // ========== 기부 함수 ==========
    /**
     * @dev 네이티브 토큰(ETH) 기부
     */
    function donateNative() external payable nonReentrant {
        if (acceptedToken != address(0)) revert InvalidToken();
        if (msg.value == 0) revert ZeroAmount();
        if (deadline != 0 && block.timestamp > deadline) revert DeadlinePassed();
        if (paidOut) revert AlreadyPaidOut();

        _registerDonor(msg.sender);
        contributions[msg.sender] += msg.value;
        raised += msg.value;

        emit Donated(msg.sender, msg.value, block.timestamp);

        // 목표 달성 시 이벤트 발생
        if (raised >= goal) {
            emit GoalReached(raised, block.timestamp);
        }
    }

    /**
     * @dev ERC20 토큰 기부
     * @param amount 기부 금액
     */
    function donate(uint256 amount) external nonReentrant {
        if (acceptedToken == address(0)) revert InvalidToken();
        if (amount == 0) revert ZeroAmount();
        if (deadline != 0 && block.timestamp > deadline) revert DeadlinePassed();
        if (paidOut) revert AlreadyPaidOut();

        IERC20 token = IERC20(acceptedToken);
        token.safeTransferFrom(msg.sender, address(this), amount);

        _registerDonor(msg.sender);
        contributions[msg.sender] += amount;
        raised += amount;

        emit Donated(msg.sender, amount, block.timestamp);

        // 목표 달성 시 이벤트 발생
        if (raised >= goal) {
            emit GoalReached(raised, block.timestamp);
        }
    }

    // ========== 출금 함수 ==========
    /**
     * @dev 목표 달성 시 수혜자에게 송금 (누구나 호출 가능 - Pull over Push 패턴)
     */
    function payout() external nonReentrant {
        if (paidOut) revert AlreadyPaidOut();
        if (raised < goal) revert GoalNotReached();

        paidOut = true;

        // 수수료 계산
        uint256 platformFee = (raised * platformFeeRate) / 10000;
        uint256 beneficiaryAmount = raised - platformFee;

        // 송금 수행 (체크-이펙트-상호작용 패턴)
        if (acceptedToken == address(0)) {
            // 네이티브 토큰 송금
            (bool successBeneficiary, ) = beneficiary.call{value: beneficiaryAmount}("");
            if (!successBeneficiary) revert TransferFailed();

            if (platformFee > 0 && platformFeeRecipient != address(0)) {
                (bool successPlatform, ) = platformFeeRecipient.call{value: platformFee}("");
                if (!successPlatform) revert TransferFailed();
            }
        } else {
            // ERC20 토큰 송금
            IERC20 token = IERC20(acceptedToken);
            token.safeTransfer(beneficiary, beneficiaryAmount);

            if (platformFee > 0 && platformFeeRecipient != address(0)) {
                token.safeTransfer(platformFeeRecipient, platformFee);
            }
        }

        emit PaidOut(beneficiary, beneficiaryAmount, platformFee, block.timestamp);
    }

    // ========== 환불 함수 ==========
    /**
     * @dev 마감 실패 시 기부자가 환불 요청 (Pull 패턴)
     */
    function refund() external nonReentrant {
        _validateRefundWindow();

        bool refunded = _processRefund(msg.sender);
        if (!refunded) revert NoContribution();
    }

    /**
     * @dev 마감 실패 시 전체 기부자를 대상으로 배치 환불 처리
     * @param batchSize 한 번에 처리할 최대 환불 건수
     */
    function refundAll(uint256 batchSize) external nonReentrant {
        _validateRefundWindow();
        if (batchSize == 0) revert InvalidBatchSize();

        uint256 totalDonors = donors.length;
        if (refundCursor >= totalDonors) revert AllRefundsProcessed();

        uint256 processed;
        while (refundCursor < totalDonors && processed < batchSize) {
            address donor = donors[refundCursor];
            refundCursor++;

            if (_processRefund(donor)) {
                processed++;
            }
        }

        emit RefundBatchProcessed(processed, refundCursor, block.timestamp);
    }

    // ========== 조회 함수 ==========
    /**
     * @dev 목표 달성 여부 확인
     */
    function isGoalReached() external view returns (bool) {
        return raised >= goal;
    }

    /**
     * @dev 현재 잔액 조회
     */
    function balance() external view returns (uint256) {
        if (acceptedToken == address(0)) {
            return address(this).balance;
        } else {
            return IERC20(acceptedToken).balanceOf(address(this));
        }
    }

    /**
     * @dev 마감 여부 확인
     */
    function isExpired() external view returns (bool) {
        if (deadline == 0) return false;
        return block.timestamp > deadline;
    }

    /**
     * @dev 환불 가능 여부 확인
     */
    function canRefund() external view returns (bool) {
        if (paidOut) return false;
        if (deadline == 0) return false;
        if (block.timestamp <= deadline) return false;
        if (raised >= goal) return false;
        return true;
    }

    /**
     * @dev 출금 가능 여부 확인
     */
    function canPayout() external view returns (bool) {
        if (paidOut) return false;
        return raised >= goal;
    }

    // ========== 내부 유틸리티 ==========
    function _registerDonor(address donor) internal {
        if (!donorRegistered[donor]) {
            donorRegistered[donor] = true;
            donors.push(donor);
        }
    }

    function _validateRefundWindow() internal view {
        if (paidOut) revert AlreadyPaidOut();
        if (deadline == 0 || block.timestamp <= deadline) revert DeadlinePassed();
        if (raised >= goal) revert GoalAlreadyReached();
    }

    function _processRefund(address donor) internal returns (bool) {
        uint256 contribution = contributions[donor];
        if (contribution == 0) {
            return false;
        }

        contributions[donor] = 0;
        raised -= contribution;

        _transferRefund(donor, contribution);

        emit Refunded(donor, contribution, block.timestamp);
        return true;
    }

    function _transferRefund(address to, uint256 amount) internal {
        if (acceptedToken == address(0)) {
            (bool success, ) = to.call{value: amount}("");
            if (!success) revert TransferFailed();
        } else {
            IERC20 token = IERC20(acceptedToken);
            token.safeTransfer(to, amount);
        }
    }
}
