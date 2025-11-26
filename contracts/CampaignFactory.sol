// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/proxy/Clones.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "./Campaign.sol";

/**
 * @title CampaignFactory
 * @dev 캠페인 생성 및 관리 팩토리 컨트랙트 (UUPS Upgradeable)
 * @notice EIP-1167 클론 패턴을 사용하여 가스 효율적으로 캠페인 생성
 */
contract CampaignFactory is Initializable, OwnableUpgradeable, UUPSUpgradeable {
    using Clones for address;

    // ========== 상태 변수 ==========
    address public campaignImplementation;   // Campaign 구현체 주소
    uint256 public platformFeeRate;          // 플랫폼 수수료율 (basis points, 예: 250 = 2.5%)
    address public platformFeeRecipient;     // 플랫폼 수수료 수령 주소
    
    // 허용된 토큰 목록
    mapping(address => bool) public allowedTokens;
    
    // 생성된 모든 캠페인 목록
    address[] public campaigns;
    
    // 캠페인 ID to 캠페인 주소 매핑 (백엔드 연동용)
    mapping(uint256 => address) public campaignById;
    
    // 수혜자별 캠페인 목록
    mapping(address => address[]) public campaignsByBeneficiary;
    
    // 캠페인 생성자별 캠페인 목록 (누가 생성했는지 추적)
    mapping(address => address[]) public campaignsByCreator;
    
    // 캠페인 주소 → 생성자 주소 매핑
    mapping(address => address) public campaignCreator;

    // ========== 저장소 갭 (향후 업그레이드를 위한 공간 확보) ==========
    uint256[42] private __gap;

    // ========== 이벤트 ==========
    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed campaignAddress,
        address indexed beneficiary,
        address creator,
        uint256 goal,
        uint256 deadline,
        address acceptedToken,
        uint256 timestamp
    );
    event CampaignImplementationUpdated(address oldImplementation, address newImplementation);
    event PlatformFeeRateUpdated(uint256 oldRate, uint256 newRate);
    event PlatformFeeRecipientUpdated(address oldRecipient, address newRecipient);
    event TokenAllowanceUpdated(address indexed token, bool allowed);

    // ========== 에러 정의 ==========
    error TokenNotAllowed();
    error CampaignAlreadyExists();
    error InvalidFeeRate();
    error InvalidRecipient();
    error InvalidImplementation();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // ========== 초기화 ==========
    /**
     * @dev 팩토리 초기화 (프록시 배포 시 호출)
     * @param _platformFeeRate 초기 플랫폼 수수료율
     * @param _platformFeeRecipient 플랫폼 수수료 수령 주소
     */
    function initialize(
        uint256 _platformFeeRate,
        address _platformFeeRecipient
    ) external initializer {
        if (_platformFeeRate > 1000) revert InvalidFeeRate(); // 최대 10%
        if (_platformFeeRecipient == address(0)) revert InvalidRecipient();

        __Ownable_init(msg.sender);
        __UUPSUpgradeable_init();

        // Campaign 구현체 배포
        campaignImplementation = address(new Campaign());
        
        platformFeeRate = _platformFeeRate;
        platformFeeRecipient = _platformFeeRecipient;
        
        // 네이티브 ETH는 기본적으로 허용
        allowedTokens[address(0)] = true;
    }

    // ========== 캠페인 생성 ==========
    /**
     * @dev 새로운 캠페인 생성 (누구나 호출 가능)
     * @param campaignId 백엔드 DB의 캠페인 ID
     * @param beneficiary 수혜자 주소
     * @param goal 목표 금액
     * @param deadline 마감 시간 (0이면 무기한)
     * @param acceptedToken 허용 토큰 주소 (address(0)이면 ETH)
     * @return campaignAddress 생성된 캠페인 주소
     * @notice 일반 사용자도 캠페인을 생성할 수 있습니다
     */
    function createCampaign(
        uint256 campaignId,
        address beneficiary,
        uint256 goal,
        uint256 deadline,
        address acceptedToken
    ) external returns (address campaignAddress) {
        // 토큰 허용 여부 확인
        if (!allowedTokens[acceptedToken]) revert TokenNotAllowed();
        
        // 동일한 ID로 이미 생성된 캠페인이 있는지 확인
        if (campaignById[campaignId] != address(0)) revert CampaignAlreadyExists();

        // EIP-1167 클론 생성
        campaignAddress = campaignImplementation.clone();
        
        // 캠페인 초기화
        Campaign(campaignAddress).initialize(
            beneficiary,
            goal,
            deadline,
            acceptedToken,
            platformFeeRate,
            platformFeeRecipient
        );

        // 매핑 저장
        campaigns.push(campaignAddress);
        campaignById[campaignId] = campaignAddress;
        campaignsByBeneficiary[beneficiary].push(campaignAddress);
        
        // 생성자 정보 저장
        campaignsByCreator[msg.sender].push(campaignAddress);
        campaignCreator[campaignAddress] = msg.sender;

        emit CampaignCreated(
            campaignId,
            campaignAddress,
            beneficiary,
            msg.sender,
            goal,
            deadline,
            acceptedToken,
            block.timestamp
        );

        return campaignAddress;
    }

    // ========== 관리자 함수 ==========
    /**
     * @dev Campaign 구현체 주소 업데이트 (새로운 버전 배포 시)
     * @param newImplementation 새로운 구현체 주소
     */
    function updateCampaignImplementation(address newImplementation) external onlyOwner {
        if (newImplementation == address(0)) revert InvalidImplementation();
        
        address oldImplementation = campaignImplementation;
        campaignImplementation = newImplementation;
        
        emit CampaignImplementationUpdated(oldImplementation, newImplementation);
    }

    /**
     * @dev 플랫폼 수수료율 업데이트
     * @param newRate 새로운 수수료율 (basis points)
     */
    function updatePlatformFeeRate(uint256 newRate) external onlyOwner {
        if (newRate > 1000) revert InvalidFeeRate(); // 최대 10%
        
        uint256 oldRate = platformFeeRate;
        platformFeeRate = newRate;
        
        emit PlatformFeeRateUpdated(oldRate, newRate);
    }

    /**
     * @dev 플랫폼 수수료 수령 주소 업데이트
     * @param newRecipient 새로운 수령 주소
     */
    function updatePlatformFeeRecipient(address newRecipient) external onlyOwner {
        if (newRecipient == address(0)) revert InvalidRecipient();
        
        address oldRecipient = platformFeeRecipient;
        platformFeeRecipient = newRecipient;
        
        emit PlatformFeeRecipientUpdated(oldRecipient, newRecipient);
    }

    /**
     * @dev 토큰 허용 여부 설정
     * @param token 토큰 주소 (address(0)이면 ETH)
     * @param allowed 허용 여부
     */
    function setTokenAllowance(address token, bool allowed) external onlyOwner {
        allowedTokens[token] = allowed;
        emit TokenAllowanceUpdated(token, allowed);
    }

    /**
     * @dev 여러 토큰의 허용 여부를 일괄 설정
     * @param tokens 토큰 주소 배열
     * @param allowed 허용 여부 배열
     */
    function setTokenAllowanceBatch(
        address[] calldata tokens,
        bool[] calldata allowed
    ) external onlyOwner {
        require(tokens.length == allowed.length, "Length mismatch");
        
        for (uint256 i = 0; i < tokens.length; i++) {
            allowedTokens[tokens[i]] = allowed[i];
            emit TokenAllowanceUpdated(tokens[i], allowed[i]);
        }
    }

    // ========== UUPS 업그레이드 권한 ==========
    /**
     * @dev UUPS 업그레이드 권한 체크 (오직 owner만 업그레이드 가능)
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    // ========== 조회 함수 ==========
    /**
     * @dev 생성된 모든 캠페인 수 조회
     */
    function getCampaignCount() external view returns (uint256) {
        return campaigns.length;
    }

    /**
     * @dev 특정 수혜자의 캠페인 수 조회
     */
    function getCampaignCountByBeneficiary(address beneficiary) external view returns (uint256) {
        return campaignsByBeneficiary[beneficiary].length;
    }

    /**
     * @dev 특정 범위의 캠페인 목록 조회 (페이지네이션)
     * @param offset 시작 인덱스
     * @param limit 조회 개수
     */
    function getCampaigns(uint256 offset, uint256 limit) external view returns (address[] memory) {
        if (offset >= campaigns.length) {
            return new address[](0);
        }
        
        uint256 end = offset + limit;
        if (end > campaigns.length) {
            end = campaigns.length;
        }
        
        uint256 resultLength = end - offset;
        address[] memory result = new address[](resultLength);
        
        for (uint256 i = 0; i < resultLength; i++) {
            result[i] = campaigns[offset + i];
        }
        
        return result;
    }

    /**
     * @dev 특정 수혜자의 캠페인 목록 조회
     * @param beneficiary 수혜자 주소
     */
    function getCampaignsByBeneficiary(address beneficiary) external view returns (address[] memory) {
        return campaignsByBeneficiary[beneficiary];
    }

    /**
     * @dev 특정 생성자가 만든 캠페인 목록 조회
     * @param creator 생성자 주소
     */
    function getCampaignsByCreator(address creator) external view returns (address[] memory) {
        return campaignsByCreator[creator];
    }

    /**
     * @dev 특정 생성자가 만든 캠페인 수 조회
     * @param creator 생성자 주소
     */
    function getCampaignCountByCreator(address creator) external view returns (uint256) {
        return campaignsByCreator[creator].length;
    }

    /**
     * @dev 캠페인 ID로 캠페인 주소 조회
     * @param campaignId 백엔드 DB의 캠페인 ID
     */
    function getCampaignAddress(uint256 campaignId) external view returns (address) {
        return campaignById[campaignId];
    }

    /**
     * @dev 캠페인 상세 정보 조회
     * @param campaignAddress 캠페인 주소
     */
    function getCampaignDetails(address campaignAddress) external view returns (
        address beneficiary,
        uint256 goal,
        uint256 deadline,
        uint256 raised,
        address acceptedToken,
        bool paidOut,
        bool isGoalReached,
        bool canRefund,
        bool canPayout
    ) {
        Campaign campaign = Campaign(campaignAddress);
        
        return (
            campaign.beneficiary(),
            campaign.goal(),
            campaign.deadline(),
            campaign.raised(),
            campaign.acceptedToken(),
            campaign.paidOut(),
            campaign.isGoalReached(),
            campaign.canRefund(),
            campaign.canPayout()
        );
    }

    /**
     * @dev 버전 정보 조회 (업그레이드 추적용)
     */
    function version() external pure returns (string memory) {
        return "1.1.0";
    }
}
