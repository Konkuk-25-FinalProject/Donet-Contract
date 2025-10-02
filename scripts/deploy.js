const hre = require("hardhat");
const { upgrades } = require("hardhat");

async function main() {
  console.log("🚀 Donet 업그레이더블 스마트 컨트랙트 배포를 시작합니다...\n");

  // 배포자 주소 확인
  const [deployer] = await ethers.getSigners();
  console.log("📝 배포자 주소:", deployer.address);
  
  const balance = await ethers.provider.getBalance(deployer.address);
  console.log("💰 배포자 잔액:", ethers.formatEther(balance), "ETH\n");

  // 플랫폼 설정
  const PLATFORM_FEE_RATE = 250; // 2.5% (basis points)
  const PLATFORM_FEE_RECIPIENT = deployer.address; // 수수료 수령 주소 (실제 운영 시 변경 필요)

  console.log("⚙️  플랫폼 설정:");
  console.log("   - 수수료율:", PLATFORM_FEE_RATE / 100, "%");
  console.log("   - 수수료 수령 주소:", PLATFORM_FEE_RECIPIENT);
  console.log("");

  // CampaignFactory 배포 (UUPS Proxy)
  console.log("📦 CampaignFactory를 UUPS 프록시로 배포 중...");
  const CampaignFactory = await ethers.getContractFactory("CampaignFactory");
  
  const factory = await upgrades.deployProxy(
    CampaignFactory,
    [PLATFORM_FEE_RATE, PLATFORM_FEE_RECIPIENT],
    { 
      kind: 'uups',
      initializer: 'initialize'
    }
  );

  await factory.waitForDeployment();
  const factoryProxyAddress = await factory.getAddress();

  console.log("✅ CampaignFactory 프록시 배포 완료!");
  console.log("   프록시 주소:", factoryProxyAddress);
  
  // 구현체 주소 확인
  const implementationAddress = await upgrades.erc1967.getImplementationAddress(factoryProxyAddress);
  console.log("   구현체 주소:", implementationAddress);
  
  // Campaign 구현체 주소 확인
  const campaignImplementation = await factory.campaignImplementation();
  console.log("   Campaign 구현체:", campaignImplementation);
  console.log("");

  // 허용 토큰 설정 (예시)
  console.log("🪙  허용 토큰 설정 중...");
  console.log("   - ETH (네이티브): 기본 허용됨");
  
  // 추가 ERC20 토큰이 있다면 여기서 설정
  // 예: USDT, USDC 등
  // const USDT_ADDRESS = "0x...";
  // await factory.setTokenAllowance(USDT_ADDRESS, true);
  // console.log("   - USDT:", USDT_ADDRESS);
  
  console.log("");

  // 버전 확인
  const version = await factory.version();
  console.log("📌 컨트랙트 버전:", version);
  console.log("");

  // 배포 정보 요약
  console.log("=" .repeat(60));
  console.log("🎉 배포 완료!");
  console.log("=" .repeat(60));
  console.log("");
  console.log("📋 배포된 컨트랙트 정보:");
  console.log("   - CampaignFactory (프록시):", factoryProxyAddress);
  console.log("   - CampaignFactory (구현체):", implementationAddress);
  console.log("   - Campaign 구현체:", campaignImplementation);
  console.log("");
  console.log("🔗 네트워크:", hre.network.name);
  console.log("");
  console.log("📝 다음 단계:");
  console.log("   1. .env 파일에 배포된 프록시 주소 저장");
  console.log("   2. Etherscan에서 프록시 검증 (자동 감지됨)");
  console.log("   3. 백엔드에 프록시 주소 연동");
  console.log("   4. 프론트엔드에 ABI 파일 복사");
  console.log("   5. 업그레이드가 필요하면 scripts/upgrade.js 사용");
  console.log("");
  console.log("⚠️  중요: 프록시 주소를 사용하세요, 구현체 주소가 아닙니다!");
  console.log("");

  // 배포 정보를 JSON 파일로 저장
  const fs = require("fs");
  const deploymentInfo = {
    network: hre.network.name,
    chainId: (await ethers.provider.getNetwork()).chainId.toString(),
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    version: version,
    contracts: {
      CampaignFactoryProxy: factoryProxyAddress,
      CampaignFactoryImplementation: implementationAddress,
      CampaignImplementation: campaignImplementation
    },
    config: {
      platformFeeRate: PLATFORM_FEE_RATE,
      platformFeeRecipient: PLATFORM_FEE_RECIPIENT
    }
  };

  const deploymentDir = "./deployments";
  if (!fs.existsSync(deploymentDir)) {
    fs.mkdirSync(deploymentDir, { recursive: true });
  }

  const deploymentFile = `${deploymentDir}/${hre.network.name}.json`;
  fs.writeFileSync(deploymentFile, JSON.stringify(deploymentInfo, null, 2));
  console.log(`💾 배포 정보가 ${deploymentFile}에 저장되었습니다.`);
  console.log("");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ 배포 실패:", error);
    process.exit(1);
  });
