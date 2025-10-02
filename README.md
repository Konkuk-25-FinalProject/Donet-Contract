# Donet 스마트 컨트랙트

블록체인 기반 기부 플랫폼의 스마트 컨트랙트입니다. EIP-1167 클론 패턴과 OpenZeppelin 라이브러리를 사용하여 안전하고 가스 효율적인 기부 시스템을 구현했습니다.

## 📋 목차

- [주요 기능](#주요-기능)
- [컨트랙트 구조](#컨트랙트-구조)
- [설치 및 설정](#설치-및-설정)
- [배포](#배포)
- [사용법](#사용법)
- [API 연동](#api-연동)
- [보안 고려사항](#보안-고려사항)

## 🎯 주요 기능

### CampaignFactory
- ✅ EIP-1167 클론 패턴을 사용한 가스 효율적인 캠페인 생성
- ✅ 플랫폼 수수료율 관리 (기본 2.5%)
- ✅ 허용 토큰 화이트리스트 관리
- ✅ 캠페인 ID 매핑 (백엔드 연동)
- ✅ 페이지네이션 지원 조회 함수

### Campaign
- ✅ 네이티브 ETH 및 ERC-20 토큰 기부
- ✅ 목표 달성 시 자동 송금
- ✅ 마감 실패 시 환불 기능
- ✅ ReentrancyGuard 적용
- ✅ 체크-이펙트-상호작용 패턴
- ✅ Pull over Push 패턴으로 안전한 송금

## 🏗 컨트랙트 구조

```
contracts/
├── CampaignFactory.sol  # 캠페인 생성 팩토리
└── Campaign.sol         # 개별 캠페인 로직
```

### CampaignFactory
캠페인 생성 전용 컨트랙트입니다. 백엔드에서 검증을 완료한 후에만 호출합니다.

**주요 함수:**
- `createCampaign()`: 새로운 캠페인 생성
- `setTokenAllowance()`: 허용 토큰 설정
- `updatePlatformFeeRate()`: 수수료율 변경
- `getCampaignDetails()`: 캠페인 상세 정보 조회

### Campaign
개별 캠페인 인스턴스입니다. 클론 패턴으로 배포됩니다.

**상태 변수:**
- `beneficiary`: 수혜자 지갑 주소
- `goal`: 목표 금액
- `deadline`: 마감 시간 (0이면 무기한)
- `raised`: 현재 모금액
- `acceptedToken`: 허용 토큰 (address(0)이면 ETH)

**주요 함수:**
- `donateNative()`: ETH 기부
- `donate()`: ERC-20 토큰 기부
- `payout()`: 목표 달성 시 수혜자에게 송금
- `refund()`: 마감 실패 시 환불
- `isGoalReached()`: 목표 달성 여부 확인

## 🚀 설치 및 설정

### 1. 의존성 설치

```bash
npm install
```

### 2. 환경 변수 설정

`.env` 파일을 생성하고 다음 내용을 입력하세요:

```bash
# RPC URLs
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY

# Private Key (배포용 계정)
PRIVATE_KEY=your_private_key_here

# Etherscan API Key (컨트랙트 검증용)
ETHERSCAN_API_KEY=your_etherscan_api_key_here
```

### 3. 컴파일

```bash
npm run compile
```

## 📦 배포

### 로컬 네트워크 (테스트용)

1. Hardhat 로컬 노드 시작:
```bash
npx hardhat node
```

2. 다른 터미널에서 배포:
```bash
npm run deploy:localhost
```

### Sepolia 테스트넷

```bash
npm run deploy:sepolia
```

### 메인넷

```bash
npx hardhat run scripts/deploy.js --network mainnet
```

## 💻 사용법

### 1. 캠페인 생성 (백엔드에서 호출)

```javascript
const factory = await ethers.getContractAt("CampaignFactory", factoryAddress);

const tx = await factory.createCampaign(
  campaignId,        // 백엔드 DB의 캠페인 ID
  beneficiary,       // 수혜자 주소
  goal,              // 목표 금액 (wei)
  deadline,          // 마감 시간 (Unix timestamp, 0이면 무기한)
  acceptedToken      // 허용 토큰 (address(0)이면 ETH)
);

const receipt = await tx.wait();
const event = receipt.logs.find(log => log.fragment.name === "CampaignCreated");
const campaignAddress = event.args.campaignAddress;
```

### 2. 기부하기

**ETH 기부:**
```javascript
const campaign = await ethers.getContractAt("Campaign", campaignAddress);

await campaign.donateNative({
  value: ethers.parseEther("1.0") // 1 ETH
});
```

**ERC-20 토큰 기부:**
```javascript
// 먼저 토큰 승인
const token = await ethers.getContractAt("IERC20", tokenAddress);
await token.approve(campaignAddress, amount);

// 기부
const campaign = await ethers.getContractAt("Campaign", campaignAddress);
await campaign.donate(amount);
```

### 3. 출금하기 (목표 달성 시)

```javascript
const campaign = await ethers.getContractAt("Campaign", campaignAddress);

// 목표 달성 여부 확인
const isGoalReached = await campaign.isGoalReached();

if (isGoalReached) {
  // 누구나 호출 가능 (Pull 패턴)
  await campaign.payout();
}
```

### 4. 환불받기 (마감 실패 시)

```javascript
const campaign = await ethers.getContractAt("Campaign", campaignAddress);

// 환불 가능 여부 확인
const canRefund = await campaign.canRefund();

if (canRefund) {
  await campaign.refund();
}
```

## 🔗 API 연동

백엔드와의 연동 흐름:

### 1. 캠페인 생성 플로우

```
사용자 → 백엔드 → 스마트 컨트랙트
         ↓
    검증 & DB 저장
         ↓
    Factory.createCampaign()
         ↓
    캠페인 주소 반환
         ↓
    DB에 주소 저장
```

### 2. 기부 플로우

```
사용자 → 프론트엔드 → 스마트 컨트랙트
                    ↓
                Campaign.donate()
                    ↓
                이벤트 발생
                    ↓
    백엔드 ← 이벤트 리스닝
      ↓
   DB 업데이트
```

### 3. 주요 이벤트

**CampaignCreated**
```solidity
event CampaignCreated(
    uint256 indexed campaignId,
    address indexed campaignAddress,
    address indexed beneficiary,
    uint256 goal,
    uint256 deadline,
    address acceptedToken,
    uint256 timestamp
);
```

**Donated**
```solidity
event Donated(
    address indexed donor,
    uint256 amount,
    uint256 timestamp
);
```

**GoalReached**
```solidity
event GoalReached(
    uint256 total,
    uint256 timestamp
);
```

**PaidOut**
```solidity
event PaidOut(
    address indexed beneficiary,
    uint256 amount,
    uint256 platformFee,
    uint256 timestamp
);
```

## 🔐 보안 고려사항

### 구현된 보안 패턴

1. **ReentrancyGuard**: 재진입 공격 방지
2. **체크-이펙트-상호작용**: 상태 변경 후 외부 호출
3. **Pull over Push**: 안전한 송금 패턴
4. **SafeERC20**: ERC-20 토큰 안전한 전송
5. **Ownable**: 관리자 권한 제어

### 권장사항

- ✅ 배포 전 충분한 테스트 수행
- ✅ 메인넷 배포 전 감사(Audit) 권장
- ✅ 멀티시그 지갑으로 Factory 소유권 관리
- ✅ 이벤트 리스닝으로 실시간 모니터링
- ✅ 긴급 정지 메커니즘 고려 (필요 시 추가)

## 📊 가스 최적화

- EIP-1167 클론 패턴으로 캠페인 생성 비용 절감 (~90% 감소)
- 불필요한 저장소 사용 최소화
- 이벤트 로그 활용으로 온체인 저장 감소
- View 함수로 읽기 전용 조회 무료

## 🧪 테스트

```bash
npm test
```


# Donet-Contract
