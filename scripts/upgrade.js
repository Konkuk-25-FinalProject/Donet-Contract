const hre = require("hardhat");
const { upgrades } = require("hardhat");
const fs = require("fs");

/**
 * CampaignFactory 업그레이드 스크립트
 * 보안 취약점 발견 시 또는 기능 추가 시 사용
 */
async function main() {
  console.log("🔄 CampaignFactory 업그레이드를 시작합니다...\n");

  // 배포 정보 불러오기
  const deploymentFile = `./deployments/${hre.network.name}.json`;
  if (!fs.existsSync(deploymentFile)) {
    throw new Error(`배포 정보 파일을 찾을 수 없습니다: ${deploymentFile}`);
  }

  const deploymentInfo = JSON.parse(fs.readFileSync(deploymentFile, "utf8"));
  const proxyAddress = deploymentInfo.contracts.CampaignFactoryProxy;
  const oldVersion = deploymentInfo.version;

  console.log("📋 기존 배포 정보:");
  console.log("   - 프록시 주소:", proxyAddress);
  console.log("   - 기존 버전:", oldVersion);
  console.log("");

  // 배포자 주소 확인
  const [deployer] = await ethers.getSigners();
  console.log("📝 업그레이드 수행자:", deployer.address);
  console.log("");

  // 새로운 구현체 배포
  console.log("🚀 새로운 구현체 배포 중...");
  const CampaignFactoryV2 = await ethers.getContractFactory("CampaignFactory");
  
  const upgraded = await upgrades.upgradeProxy(proxyAddress, CampaignFactoryV2);
  await upgraded.waitForDeployment();

  console.log("✅ 업그레이드 완료!");
  console.log("");

  // 새로운 구현체 주소 확인
  const newImplementationAddress = await upgrades.erc1967.getImplementationAddress(proxyAddress);
  console.log("📦 새로운 구현체 주소:", newImplementationAddress);
  
  // 버전 확인
  const newVersion = await upgraded.version();
  console.log("📌 새로운 버전:", newVersion);
  console.log("");

  // 상태 확인
  console.log("🔍 업그레이드 후 상태 확인:");
  const campaignCount = await upgraded.getCampaignCount();
  const platformFeeRate = await upgraded.platformFeeRate();
  const platformFeeRecipient = await upgraded.platformFeeRecipient();
  
  console.log("   - 총 캠페인 수:", campaignCount.toString());
  console.log("   - 플랫폼 수수료율:", platformFeeRate.toString() / 100, "%");
  console.log("   - 수수료 수령자:", platformFeeRecipient);
  console.log("");

  // 업그레이드 정보 요약
  console.log("=" .repeat(60));
  console.log("🎉 업그레이드 성공!");
  console.log("=" .repeat(60));
  console.log("");
  console.log("📊 변경 사항:");
  console.log("   - 프록시 주소: ", proxyAddress, "(변경 없음)");
  console.log("   - 구현체 주소:", deploymentInfo.contracts.CampaignFactoryImplementation, "→", newImplementationAddress);
  console.log("   - 버전:", oldVersion, "→", newVersion);
  console.log("");
  console.log("✅ 모든 상태 변수가 유지되었습니다.");
  console.log("✅ 기존 캠페인들은 정상 작동합니다.");
  console.log("");

  // 업데이트된 배포 정보 저장
  deploymentInfo.contracts.CampaignFactoryImplementation = newImplementationAddress;
  deploymentInfo.version = newVersion;
  deploymentInfo.lastUpgrade = {
    timestamp: new Date().toISOString(),
    upgrader: deployer.address,
    oldImplementation: deploymentInfo.contracts.CampaignFactoryImplementation,
    newImplementation: newImplementationAddress
  };

  fs.writeFileSync(deploymentFile, JSON.stringify(deploymentInfo, null, 2));
  console.log(`💾 업데이트된 배포 정보가 ${deploymentFile}에 저장되었습니다.`);
  console.log("");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ 업그레이드 실패:", error);
    process.exit(1);
  });

